terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.40"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.0"
    }
    null = {
      source  = "hashicorp/null"
      version = "~> 3.0"
    }
  }
}

# ── Passwords ─────────────────────────────────────────────────────────────────
# Generated once per environment at creation time; never rotated by Terraform.
# ignore_changes = [result] prevents regeneration on re-apply.
# The SSM parameters that embed these values carry ignore_changes = [value] so
# that existing environments are not disrupted when this change is first applied.

resource "random_password" "db_master" {
  length  = 32
  special = false # Avoid URL-encoding issues in DSN connection strings
  lifecycle {
    ignore_changes = [result]
  }
}

resource "random_password" "admin_db" {
  length  = 32
  special = false
  lifecycle {
    ignore_changes = [result]
  }
}

resource "random_password" "app_db" {
  length  = 32
  special = false
  lifecycle {
    ignore_changes = [result]
  }
}

# DB subnet group — private subnets only (no internet route).
# AWS requires at least 2 subnets across 2 AZs even for single-AZ RDS instances.
resource "aws_db_subnet_group" "main" {
  name        = "${var.project_name}-${var.environment}-rds"
  subnet_ids  = var.private_subnet_ids
  description = "RDS subnet group — private subnets only (multi-AZ for AWS requirement)"

  tags = {
    Name        = "${var.project_name}-${var.environment}-rds"
    Project     = var.project_name
    Environment = var.environment
  }
}

# ── RDS Parameter Group (pgaudit + connection logging) ────────────────────────
# pgaudit: DDL and role changes only. "all" is too verbose for db.t4g.micro;
# add "write" to pgaudit.log if DML auditing becomes required later.
# shared_preload_libraries requires a reboot to take effect (apply_method = "pending-reboot").
# Schedule the reboot during the maintenance window (see docs/runbooks/operational-readiness.md).

resource "aws_db_parameter_group" "main" {
  name   = "${var.project_name}-${var.environment}-pg18"
  family = "postgres18"

  parameter {
    name         = "shared_preload_libraries"
    value        = "pgaudit"
    apply_method = "pending-reboot"
  }

  parameter {
    name  = "pgaudit.log"
    value = "ddl,role,misc_or_set"
  }

  parameter {
    name  = "log_connections"
    value = "1"
  }

  parameter {
    name  = "log_disconnections"
    value = "1"
  }

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

# ── CloudWatch Log Group for RDS ─────────────────────────────────────────────
# Must exist before the RDS instance enables log export (depends_on on the instance).

resource "aws_cloudwatch_log_group" "rds" {
  name              = "/aws/rds/instance/${var.project_name}-${var.environment}/postgresql"
  retention_in_days = var.log_retention_days

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

# RDS PostgreSQL 18 — db.t4g.micro, 20 GB gp3, private subnet
resource "aws_db_instance" "main" {
  identifier = "${var.project_name}-${var.environment}"

  engine         = "postgres"
  engine_version = "18" # Verify availability: aws rds describe-db-engine-versions --engine postgres --query "DBEngineVersions[].EngineVersion"
  instance_class = "db.t4g.micro"

  allocated_storage     = 20
  max_allocated_storage = 100
  storage_type          = "gp3"
  storage_encrypted     = true

  db_name  = var.db_name
  username = var.db_username
  password = random_password.db_master.result

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [var.rds_sg_id]
  publicly_accessible    = false # Private subnet — no internet route
  multi_az               = false

  parameter_group_name            = aws_db_parameter_group.main.name
  enabled_cloudwatch_logs_exports = ["postgresql"]

  backup_retention_period   = 7
  skip_final_snapshot       = var.skip_final_snapshot
  final_snapshot_identifier = var.skip_final_snapshot ? null : "${var.project_name}-${var.environment}-final"

  deletion_protection = !var.skip_final_snapshot # Protect production instances

  # The master password is set once during the initial local terraform apply (Phase 4).
  # CI never passes db_password, so ignore_changes prevents Terraform from attempting
  # to update the password on subsequent applies with the empty default value.
  lifecycle {
    ignore_changes = [password]
  }

  depends_on = [aws_cloudwatch_log_group.rds]

  tags = {
    Name        = "${var.project_name}-${var.environment}"
    Project     = var.project_name
    Environment = var.environment
  }
}

# Read replicas (default 0; independently configurable)
resource "aws_db_instance" "read_replica" {
  count = var.read_replica_count

  identifier = "${var.project_name}-${var.environment}-replica-${count.index + 1}"

  replicate_source_db = aws_db_instance.main.identifier
  instance_class      = "db.t4g.micro"

  publicly_accessible = false
  skip_final_snapshot = true

  tags = {
    Name        = "${var.project_name}-${var.environment}-replica-${count.index + 1}"
    Project     = var.project_name
    Environment = var.environment
    Role        = "read-replica"
  }
}

# SSM Parameter Store — three DSNs, one per credential tier.
# DSN format follows Doctrine's DATABASE_URL convention:
#   postgresql://user:pass@host:5432/db?serverVersion=18&charset=utf8
#
# For preview environments the schema is NOT embedded here — CI appends
# ?options=--search_path%3Dpreview_N at deploy time (see deploy workflows).

# App user DSN — read by the ECS service task execution role.
resource "aws_ssm_parameter" "db_url" {
  name  = "/${var.project_name}/${var.environment}/DATABASE_URL"
  type  = "SecureString"
  value = "postgresql://${var.app_db_username}:${random_password.app_db.result}@${aws_db_instance.main.address}:5432/${var.db_name}?serverVersion=18&charset=utf8"

  lifecycle {
    ignore_changes = [value]
  }

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

# Admin role password — read by the bootstrap task execution role to CREATE ROLE admin_xxx.
# Stored separately from ADMIN_DATABASE_URL so bootstrap can pass it as a psql -v variable
# without parsing the DSN.
resource "aws_ssm_parameter" "admin_db_password" {
  name  = "/${var.project_name}/${var.environment}/DB_ROLE_ADMIN_PASSWORD"
  type  = "SecureString"
  value = random_password.admin_db.result

  lifecycle {
    ignore_changes = [value]
  }

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

# App role password — read by the bootstrap task execution role to CREATE ROLE app_xxx.
resource "aws_ssm_parameter" "app_db_password" {
  name  = "/${var.project_name}/${var.environment}/DB_ROLE_APP_PASSWORD"
  type  = "SecureString"
  value = random_password.app_db.result

  lifecycle {
    ignore_changes = [value]
  }

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

# Admin user DSN — DDL privileges; read by the migration task execution role only.
resource "aws_ssm_parameter" "admin_db_url" {
  name  = "/${var.project_name}/${var.environment}/ADMIN_DATABASE_URL"
  type  = "SecureString"
  value = "postgresql://${var.admin_db_username}:${random_password.admin_db.result}@${aws_db_instance.main.address}:5432/${var.db_name}?serverVersion=18&charset=utf8"

  lifecycle {
    ignore_changes = [value]
  }

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

# Master user DSN — superuser; read by the bootstrap task execution role only.
# Set once during the initial local terraform apply; never updated by CI.
# ignore_changes prevents the value from being overwritten when CI runs apply
# without db_password (which defaults to "").
resource "aws_ssm_parameter" "master_db_url" {
  name  = "/${var.project_name}/${var.environment}/MASTER_DATABASE_URL"
  type  = "SecureString"
  value = "postgresql://${var.db_username}:${random_password.db_master.result}@${aws_db_instance.main.address}:5432/${var.db_name}?serverVersion=18&charset=utf8"

  lifecycle {
    ignore_changes = [value]
  }

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

# ── Secrets Manager + Rotation Lambda ────────────────────────────────────────
# Created when migration_sg_id is provided (staging and production).
# Preview environments leave migration_sg_id empty — only SSM params are used.
#
# The rotation Lambda runs in the private subnet with the migration security group
# (egress to RDS 5432 + HTTPS). A VPC endpoint for secretsmanager
# (com.amazonaws.<region>.secretsmanager) is required for the Lambda to call the
# Secrets Manager API from the private subnet without a NAT Gateway.

locals {
  enable_rotation = var.migration_sg_id != ""
}

# Install pg8000 into a local package directory before zipping.
# The package/ directory is gitignored; rebuilt whenever requirements.txt or index.py changes.
resource "null_resource" "rotation_lambda_build" {
  count = local.enable_rotation ? 1 : 0

  triggers = {
    requirements = filesha256("${path.module}/../../lambda/db-rotation/requirements.txt")
    source       = filesha256("${path.module}/../../lambda/db-rotation/index.py")
  }

  provisioner "local-exec" {
    command     = "pip install -r requirements.txt -t ./package --upgrade --quiet && cp index.py ./package/"
    working_dir = "${path.module}/../../lambda/db-rotation"
  }
}

data "archive_file" "rotation_lambda" {
  count       = local.enable_rotation ? 1 : 0
  type        = "zip"
  source_dir  = "${path.module}/../../lambda/db-rotation/package"
  output_path = "${path.module}/../../lambda/db-rotation.zip"
  depends_on  = [null_resource.rotation_lambda_build]
}

resource "aws_iam_role" "rotation_lambda" {
  count = local.enable_rotation ? 1 : 0
  name  = "${var.project_name}-${var.environment}-db-rotation"

  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

resource "aws_iam_role_policy" "rotation_lambda" {
  count = local.enable_rotation ? 1 : 0
  name  = "${var.project_name}-${var.environment}-db-rotation-policy"
  role  = aws_iam_role.rotation_lambda[0].id

  policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "secretsmanager:GetSecretValue",
          "secretsmanager:DescribeSecret",
          "secretsmanager:PutSecretValue",
          "secretsmanager:UpdateSecretVersionStage",
        ]
        Resource = [
          aws_secretsmanager_secret.db_url[0].arn,
          aws_secretsmanager_secret.admin_db_url[0].arn,
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents",
        ]
        Resource = "arn:aws:logs:*:*:*"
      },
      {
        Effect = "Allow"
        Action = [
          "ec2:CreateNetworkInterface",
          "ec2:DescribeNetworkInterfaces",
          "ec2:DeleteNetworkInterface",
        ]
        Resource = "*"
      },
    ]
  })
}

resource "aws_lambda_function" "db_rotation" {
  count            = local.enable_rotation ? 1 : 0
  function_name    = "${var.project_name}-${var.environment}-db-rotation"
  runtime          = "python3.12"
  handler          = "index.lambda_handler"
  filename         = data.archive_file.rotation_lambda[0].output_path
  source_code_hash = data.archive_file.rotation_lambda[0].output_base64sha256
  role             = aws_iam_role.rotation_lambda[0].arn
  timeout          = 30

  vpc_config {
    subnet_ids         = var.private_subnet_ids
    security_group_ids = [var.migration_sg_id]
  }

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

resource "aws_lambda_permission" "secretsmanager" {
  count         = local.enable_rotation ? 1 : 0
  statement_id  = "AllowSecretsManager"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.db_rotation[0].function_name
  principal     = "secretsmanager.amazonaws.com"
}

resource "aws_secretsmanager_secret" "db_url" {
  count = local.enable_rotation ? 1 : 0
  name  = "/${var.project_name}/${var.environment}/DATABASE_URL"

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

resource "aws_secretsmanager_secret" "admin_db_url" {
  count = local.enable_rotation ? 1 : 0
  name  = "/${var.project_name}/${var.environment}/ADMIN_DATABASE_URL"

  tags = {
    Project     = var.project_name
    Environment = var.environment
  }
}

resource "aws_secretsmanager_secret_version" "db_url" {
  count         = local.enable_rotation ? 1 : 0
  secret_id     = aws_secretsmanager_secret.db_url[0].id
  secret_string = "postgresql://${var.app_db_username}:${random_password.app_db.result}@${aws_db_instance.main.address}:5432/${var.db_name}?serverVersion=18&charset=utf8"

  lifecycle {
    ignore_changes = [secret_string]
  }
}

resource "aws_secretsmanager_secret_version" "admin_db_url" {
  count         = local.enable_rotation ? 1 : 0
  secret_id     = aws_secretsmanager_secret.admin_db_url[0].id
  secret_string = "postgresql://${var.admin_db_username}:${random_password.admin_db.result}@${aws_db_instance.main.address}:5432/${var.db_name}?serverVersion=18&charset=utf8"

  lifecycle {
    ignore_changes = [secret_string]
  }
}

resource "aws_secretsmanager_secret_rotation" "db_url" {
  count               = local.enable_rotation ? 1 : 0
  secret_id           = aws_secretsmanager_secret.db_url[0].id
  rotation_lambda_arn = aws_lambda_function.db_rotation[0].arn

  rotation_rules {
    automatically_after_days = var.secret_rotation_days
  }

  depends_on = [aws_lambda_permission.secretsmanager]
}

resource "aws_secretsmanager_secret_rotation" "admin_db_url" {
  count               = local.enable_rotation ? 1 : 0
  secret_id           = aws_secretsmanager_secret.admin_db_url[0].id
  rotation_lambda_arn = aws_lambda_function.db_rotation[0].arn

  rotation_rules {
    automatically_after_days = var.secret_rotation_days
  }

  depends_on = [aws_lambda_permission.secretsmanager]
}
