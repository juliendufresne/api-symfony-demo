terraform {
  backend "s3" {}

  required_version = ">= 1.5"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    cloudflare = {
      source  = "cloudflare/cloudflare"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

provider "cloudflare" {
  api_token = var.cloudflare_api_token
}

# Read shared networking/ECR outputs from infra/main workspace
data "terraform_remote_state" "shared" {
  backend = "s3"
  config  = {
    bucket = var.tf_state_bucket
    key    = "main/terraform.tfstate"
    region = var.aws_region
  }
}

# Read shared preview RDS outputs (provisioned once by infra/environments/preview-shared/)
data "terraform_remote_state" "preview_shared" {
  backend = "s3"
  config  = {
    bucket = var.tf_state_bucket
    key    = "preview-shared/terraform.tfstate"
    region = var.aws_region
  }
}

# Read the shared base DATABASE_URL so we can append the per-PR search_path
data "aws_ssm_parameter" "shared_db_url" {
  name            = data.terraform_remote_state.preview_shared.outputs.ssm_db_url_parameter_name
  with_decryption = true
}

# Read the shared base ADMIN_DATABASE_URL so we can append the per-PR search_path
data "aws_ssm_parameter" "shared_admin_db_url" {
  name            = data.terraform_remote_state.preview_shared.outputs.ssm_admin_db_url_parameter_name
  with_decryption = true
}

# Per-PR DATABASE_URL — app user DSN with schema search_path for this PR's schema isolation.
# The shared base URL has no schema; we append ?options=--search_path%3Dpreview_N here so
# the ECS service task always resolves unqualified table names to the correct schema.
resource "aws_ssm_parameter" "db_url" {
  name  = "/${var.project_name}/preview-${var.pr_number}/DATABASE_URL"
  type  = "SecureString"
  value = "${data.aws_ssm_parameter.shared_db_url.value}&options=--search_path%3Dpreview_${var.pr_number}"

  lifecycle {
    ignore_changes = [value] # Prevent regeneration if the shared URL changes between applies
  }
}

# Per-PR ADMIN_DATABASE_URL — admin user DSN with schema search_path.
# The migration task uses this DSN so Doctrine resolves unqualified DDL to the per-PR schema.
resource "aws_ssm_parameter" "admin_db_url" {
  name  = "/${var.project_name}/preview-${var.pr_number}/ADMIN_DATABASE_URL"
  type  = "SecureString"
  value = "${data.aws_ssm_parameter.shared_admin_db_url.value}&options=--search_path%3Dpreview_${var.pr_number}"

  lifecycle {
    ignore_changes = [value]
  }
}

# APP_SECRET — stable across applies; lifecycle ignore prevents regeneration on reapply
resource "random_password" "app_secret" {
  length  = 64
  special = false
}

resource "aws_ssm_parameter" "app_secret" {
  name  = "/${var.project_name}/preview-${var.pr_number}/app-secret"
  type  = "SecureString"
  value = random_password.app_secret.result

  lifecycle {
    ignore_changes = [value]
  }
}

# JWT key parameters — created with PLACEHOLDER; populate once via docs/runbooks/jwt-keys.md
# All preview PRs can share the same key pair (push the same values to each PR's parameters).
resource "aws_ssm_parameter" "jwt_passphrase" {
  name  = "/${var.project_name}/preview-${var.pr_number}/jwt-passphrase"
  type  = "SecureString"
  value = "PLACEHOLDER"

  lifecycle {
    ignore_changes = [value]
  }
}

resource "aws_ssm_parameter" "jwt_secret_key" {
  name  = "/${var.project_name}/preview-${var.pr_number}/jwt-secret-key"
  type  = "SecureString"
  value = "PLACEHOLDER"

  lifecycle {
    ignore_changes = [value]
  }
}

resource "aws_ssm_parameter" "jwt_public_key" {
  name  = "/${var.project_name}/preview-${var.pr_number}/jwt-public-key"
  type  = "SecureString"
  value = "PLACEHOLDER"

  lifecycle {
    ignore_changes = [value]
  }
}

module "ecs_preview" {
  source = "../../modules/ecs"

  project_name       = var.project_name
  environment        = "preview-${var.pr_number}"
  image_uri          = var.image_uri
  use_spot           = true
  replica_count      = var.replica_count
  log_retention_days = 7
  vpc_id             = data.terraform_remote_state.shared.outputs.vpc_id
  public_subnet_ids  = data.terraform_remote_state.shared.outputs.public_subnet_ids
  ecs_sg_id          = data.terraform_remote_state.shared.outputs.ecs_sg_id

  # Per-PR DSNs with schema search_path embedded (app and admin tiers)
  db_url_parameter_arn       = aws_ssm_parameter.db_url.arn
  admin_db_url_parameter_arn = aws_ssm_parameter.admin_db_url.arn

  # Shared params — master DSN and role passwords come from the preview-shared workspace
  master_db_url_parameter_arn     = data.terraform_remote_state.preview_shared.outputs.ssm_master_db_url_parameter_arn
  admin_db_password_parameter_arn = data.terraform_remote_state.preview_shared.outputs.ssm_admin_db_password_parameter_arn
  app_db_password_parameter_arn   = data.terraform_remote_state.preview_shared.outputs.ssm_app_db_password_parameter_arn

  app_secret_parameter_arn     = aws_ssm_parameter.app_secret.arn
  app_db_username              = data.terraform_remote_state.preview_shared.outputs.app_db_username
  admin_db_username            = data.terraform_remote_state.preview_shared.outputs.admin_db_username
  default_uri                  = "https://pr-${var.pr_number}-api.${var.dev_domain}"
  cors_allow_origin            = "^https://pr-${var.pr_number}-[a-zA-Z0-9-]+\\.${var.dev_domain}$"
  jwt_passphrase_parameter_arn = aws_ssm_parameter.jwt_passphrase.arn
  jwt_secret_key_parameter_arn = aws_ssm_parameter.jwt_secret_key.arn
  jwt_public_key_parameter_arn = aws_ssm_parameter.jwt_public_key.arn
}

# Host-based ALB listener rule — omit priority so AWS auto-assigns (avoids collision between PRs)
resource "aws_lb_listener_rule" "preview" {
  listener_arn = data.terraform_remote_state.shared.outputs.alb_listener_arn

  action {
    type             = "forward"
    target_group_arn = module.ecs_preview.target_group_arn
  }

  condition {
    host_header {
      values = ["pr-${var.pr_number}-api.${var.dev_domain}"]
    }
  }
}

resource "cloudflare_record" "preview" {
  zone_id = var.cloudflare_zone_id
  name    = "pr-${var.pr_number}-api"
  content = data.terraform_remote_state.shared.outputs.alb_dns_name
  type    = "CNAME"
  proxied = false # Must be false — ALB DNS name, not an origin IP
  ttl     = 300
}
