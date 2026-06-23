variable "project_name" {
  description = "Short name for the project; used to prefix resource names"
  type        = string
}

variable "environment" {
  description = "Deployment environment (preview | staging | production)"
  type        = string
}

variable "image_uri" {
  description = "Full ECR image URI including tag (e.g. 123456789.dkr.ecr.eu-west-1.amazonaws.com/myapp:abc1234)"
  type        = string
}

variable "cpu" {
  description = "Fargate task CPU units (256 = 0.25 vCPU)"
  type        = number
  default     = 256
}

variable "memory" {
  description = "Fargate task memory in MiB"
  type        = number
  default     = 512
}

variable "replica_count" {
  description = "Desired number of running ECS task replicas"
  type        = number
  default     = 1
}

variable "use_spot" {
  description = "When true, use FARGATE_SPOT with FARGATE fallback (cost saving). Set to false for production."
  type        = bool
  default     = true
}

variable "vpc_id" {
  description = "ID of the VPC (from networking module output)"
  type        = string
}

variable "public_subnet_ids" {
  description = "IDs of the public subnets where ECS tasks run (public IP, inbound from ALB SG only)"
  type        = list(string)
}

variable "ecs_sg_id" {
  description = "ID of the ECS task security group (from networking module output)"
  type        = string
}

variable "db_url_parameter_arn" {
  description = "ARN of the app-user DATABASE_URL SSM parameter (from rds module output); read by the app task execution role"
  type        = string
}

variable "admin_db_url_parameter_arn" {
  description = "ARN of the admin-user ADMIN_DATABASE_URL SSM parameter (from rds module output); read by the migration task execution role only"
  type        = string
}

variable "master_db_url_parameter_arn" {
  description = "ARN of the master-user MASTER_DATABASE_URL SSM parameter (from rds module output); read by the bootstrap task execution role only"
  type        = string
}

variable "admin_db_password_parameter_arn" {
  description = "ARN of the DB_ROLE_ADMIN_PASSWORD SSM parameter (from rds module output); read by the bootstrap task execution role to CREATE ROLE admin_xxx"
  type        = string
}

variable "app_db_password_parameter_arn" {
  description = "ARN of the DB_ROLE_APP_PASSWORD SSM parameter (from rds module output); read by the bootstrap task execution role to CREATE ROLE app_xxx"
  type        = string
}

variable "app_db_username" {
  description = "PostgreSQL app role name; injected as DB_ROLE_APP into migration and bootstrap tasks so Doctrine migration helpers can GRANT privileges to the correct role"
  type        = string
}

variable "admin_db_username" {
  description = "PostgreSQL admin role name; injected as DB_ROLE_ADMIN into the bootstrap task"
  type        = string
}

variable "db_schema" {
  description = "PostgreSQL schema name for this environment; injected as DB_SCHEMA into migration and bootstrap tasks. Use a dedicated name (e.g. 'app') — never 'public'. The preview deploy workflow overrides this to 'preview_N' at run-task time."
  type        = string
  default     = "app"
}

variable "app_secret_parameter_arn" {
  description = "ARN of the SSM SecureString parameter holding APP_SECRET"
  type        = string
}

variable "worker_num" {
  description = "Number of FrankenPHP workers per container (see docs/306-production-tuning.md). Rule of thumb: vCPU x 4 for I/O-bound workloads."
  type        = number
  default     = 4
}

variable "default_uri" {
  description = "Base URL injected as DEFAULT_URI; used by Symfony router in CLI/cron contexts (e.g. email link generation). Format: https://api.example.com"
  type        = string
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days. Use 7 for preview, 30 for staging, 90 for production (SOC 2 minimum)."
  type        = number
  default     = 30
}

variable "cors_allow_origin" {
  description = "Regex for CORS allowed origins (injected as CORS_ALLOW_ORIGIN)"
  type        = string
}

variable "jwt_passphrase_parameter_arn" {
  description = "SSM SecureString ARN for JWT_PASSPHRASE"
  type        = string
}

variable "jwt_secret_key_parameter_arn" {
  description = "SSM SecureString ARN for JWT_SECRET_KEY (RSA private key PEM content)"
  type        = string
}

variable "jwt_public_key_parameter_arn" {
  description = "SSM SecureString ARN for JWT_PUBLIC_KEY (RSA public key PEM content)"
  type        = string
}

variable "db_url_secret_arn" {
  description = "Secrets Manager ARN for app-user DATABASE_URL; replaces db_url_parameter_arn for the app task when Phase 4 is applied. Empty string means Phase 4 not yet applied."
  type        = string
  default     = ""
}

variable "admin_db_url_secret_arn" {
  description = "Secrets Manager ARN for admin-user ADMIN_DATABASE_URL; replaces admin_db_url_parameter_arn for migration, schema, and dbconsole tasks when Phase 4 is applied. Empty string means Phase 4 not yet applied."
  type        = string
  default     = ""
}

