terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.40"
    }
  }
}

data "aws_availability_zones" "available" {
  state = "available"
}

# ACM certificate (pre-provisioned; ARN passed as variable — DNS validation via
# Cloudflare requires out-of-band record creation before Terraform can use it)
data "aws_acm_certificate" "main" {
  domain      = var.acm_certificate_arn == "" ? var.production_domain : ""
  statuses    = ["ISSUED"]
  most_recent = true

  # When acm_certificate_arn is provided directly, skip the data source lookup.
  # The networking module accepts acm_certificate_arn as a variable; this data
  # source is a fallback convenience and is NOT used when the variable is set.
  count = var.acm_certificate_arn == "" ? 1 : 0
}

locals {
  acm_cert_arn = var.acm_certificate_arn != "" ? var.acm_certificate_arn : data.aws_acm_certificate.main[0].arn
}

# ── VPC ──────────────────────────────────────────────────────────────────────

resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name    = "${var.project_name}-vpc"
    Project = var.project_name
  }
}

# ── Subnets ───────────────────────────────────────────────────────────────────

resource "aws_subnet" "public" {
  count = 2

  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, count.index)
  availability_zone       = data.aws_availability_zones.available.names[count.index]
  map_public_ip_on_launch = true

  tags = {
    Name    = "${var.project_name}-public-${count.index + 1}"
    Project = var.project_name
    Tier    = "public"
  }
}

# Two private subnets across different AZs — AWS requires at least 2 AZs for RDS DB subnet groups
resource "aws_subnet" "private" {
  count = 2

  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, 10 + count.index)
  availability_zone = data.aws_availability_zones.available.names[count.index]

  tags = {
    Name    = "${var.project_name}-private-${count.index + 1}"
    Project = var.project_name
    Tier    = "private"
  }
}

# ── Internet Gateway & Route Tables ──────────────────────────────────────────

resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name    = "${var.project_name}-igw"
    Project = var.project_name
  }
}

resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name    = "${var.project_name}-public-rt"
    Project = var.project_name
  }
}

resource "aws_route_table_association" "public" {
  count = 2

  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# Private subnet has no route to internet (RDS isolation)
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name    = "${var.project_name}-private-rt"
    Project = var.project_name
  }
}

resource "aws_route_table_association" "private" {
  count = 2

  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}

# ── Security Groups ───────────────────────────────────────────────────────────

# ALB: accepts HTTPS from the internet; sends to ECS tasks on port 8080
resource "aws_security_group" "alb" {
  name        = "${var.project_name}-alb-sg"
  description = "Allow HTTPS inbound; outbound to ECS tasks on 8080"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name    = "${var.project_name}-alb-sg"
    Project = var.project_name
  }
}

resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTP from internet (redirect to HTTPS)"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "alb_https" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTPS from internet"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_egress_rule" "alb_to_ecs_task" {
  security_group_id            = aws_security_group.alb.id
  description                  = "To ECS tasks on app port"
  from_port                    = 8080
  to_port                      = 8080
  ip_protocol                  = "tcp"
  referenced_security_group_id = aws_security_group.ecs_task.id
}

# ECS tasks: inbound only from ALB; outbound to internet (SSM, ECR, etc.)
resource "aws_security_group" "ecs_task" {
  name        = "${var.project_name}-ecs-task-sg"
  description = "Allow inbound from ALB only; outbound to internet"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name    = "${var.project_name}-ecs-task-sg"
    Project = var.project_name
  }
}

resource "aws_vpc_security_group_ingress_rule" "ecs_task_from_alb" {
  security_group_id            = aws_security_group.ecs_task.id
  description                  = "From ALB on app port"
  from_port                    = 8080
  to_port                      = 8080
  ip_protocol                  = "tcp"
  referenced_security_group_id = aws_security_group.alb.id
}

resource "aws_vpc_security_group_egress_rule" "ecs_task_all" {
  security_group_id = aws_security_group.ecs_task.id
  description       = "Outbound to internet"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# ECS migration tasks: inbound only from ALB is NOT needed; outbound to RDS and internet (ECR, SSM)
# This SG is attached to one-off migration and bootstrap tasks only — never to the ECS service.
resource "aws_security_group" "ecs_migration" {
  name        = "${var.project_name}-ecs-migration-sg"
  description = "Migration and bootstrap tasks only — never attached to the ECS service"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name    = "${var.project_name}-ecs-migration-sg"
    Project = var.project_name
  }
}

resource "aws_vpc_security_group_egress_rule" "ecs_migration_all" {
  security_group_id = aws_security_group.ecs_migration.id
  description       = "Outbound to internet (ECR pull, SSM parameter fetch)"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}

# RDS: inbound 5432 from app tasks (app user) and migration tasks (admin/master users)
resource "aws_security_group" "rds" {
  name        = "${var.project_name}-rds-sg"
  description = "Allow PostgreSQL from ECS app tasks and ECS migration tasks; no egress rules — RDS does not initiate outbound connections"
  vpc_id      = aws_vpc.main.id

  tags = {
    Name    = "${var.project_name}-rds-sg"
    Project = var.project_name
  }
}

# No egress rules for RDS — RDS does not initiate outbound connections.
# The absence of aws_vpc_security_group_egress_rule resources here is intentional.

resource "aws_vpc_security_group_ingress_rule" "rds_from_ecs_task" {
  security_group_id            = aws_security_group.rds.id
  description                  = "PostgreSQL from ECS app tasks (app user)"
  from_port                    = 5432
  to_port                      = 5432
  ip_protocol                  = "tcp"
  referenced_security_group_id = aws_security_group.ecs_task.id
}

resource "aws_vpc_security_group_ingress_rule" "rds_from_ecs_migration" {
  security_group_id            = aws_security_group.rds.id
  description                  = "PostgreSQL from ECS migration tasks (admin/master users)"
  from_port                    = 5432
  to_port                      = 5432
  ip_protocol                  = "tcp"
  referenced_security_group_id = aws_security_group.ecs_migration.id
}

# ── ALB Access Logs Bucket ────────────────────────────────────────────────────

data "aws_caller_identity" "current" {}

resource "aws_s3_bucket" "alb_logs" {
  bucket        = "${var.project_name}-alb-logs"
  force_destroy = false

  tags = {
    Name    = "${var.project_name}-alb-logs"
    Project = var.project_name
  }
}

resource "aws_s3_bucket_public_access_block" "alb_logs" {
  bucket = aws_s3_bucket.alb_logs.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "alb_logs" {
  bucket = aws_s3_bucket.alb_logs.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_policy" "alb_logs" {
  bucket = aws_s3_bucket.alb_logs.id

  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "logdelivery.elasticloadbalancing.amazonaws.com" }
      Action    = "s3:PutObject"
      Resource  = "${aws_s3_bucket.alb_logs.arn}/AWSLogs/${data.aws_caller_identity.current.account_id}/*"
      Condition = {
        StringEquals = { "s3:x-amz-acl" = "bucket-owner-full-control" }
      }
    }]
  })
}

# ── Shared ALB ────────────────────────────────────────────────────────────────

resource "aws_lb" "main" {
  name               = "${var.project_name}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = aws_subnet.public[*].id

  access_logs {
    bucket  = aws_s3_bucket.alb_logs.bucket
    enabled = true
  }

  depends_on = [aws_s3_bucket_policy.alb_logs]

  tags = {
    Name    = "${var.project_name}-alb"
    Project = var.project_name
  }
}

# HTTP listener — redirects all traffic to HTTPS (301)
resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.main.arn
  port              = 80
  protocol          = "HTTP"

  default_action {
    type = "redirect"
    redirect {
      port        = "443"
      protocol    = "HTTPS"
      status_code = "HTTP_301"
    }
  }

  tags = {
    Name    = "${var.project_name}-http-listener"
    Project = var.project_name
  }
}

# Single HTTPS listener; host-based routing rules are added per-environment in Story 4.2
resource "aws_lb_listener" "https" {
  load_balancer_arn = aws_lb.main.arn
  port              = 443
  protocol          = "HTTPS"
  ssl_policy        = "ELBSecurityPolicy-TLS13-1-2-2021-06"
  certificate_arn   = local.acm_cert_arn

  # Default action: 404 — all real routing is done via listener rules
  default_action {
    type = "fixed-response"
    fixed_response {
      content_type = "text/plain"
      message_body = "Not Found"
      status_code  = "404"
    }
  }

  tags = {
    Name    = "${var.project_name}-https-listener"
    Project = var.project_name
  }
}
