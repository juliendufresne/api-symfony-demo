variable "project_name" {
  description = "Short name for the project; used to prefix resource names"
  type        = string
}

variable "environment" {
  description = "Deployment environment (preview | staging | production)"
  type        = string
}

variable "private_subnet_ids" {
  description = "IDs of the private subnets for the RDS DB subnet group (from networking module output); AWS requires at least 2 subnets across different AZs"
  type        = list(string)
}

variable "rds_sg_id" {
  description = "ID of the RDS security group (from networking module output)"
  type        = string
}

variable "db_name" {
  description = "Name of the PostgreSQL database to create"
  type        = string
  default     = "app"
}

variable "db_username" {
  description = "PostgreSQL master username (rds_master equivalent — used only for the RDS instance and bootstrap)"
  type        = string
  default     = "rds_master"
}

variable "admin_db_username" {
  description = "PostgreSQL admin username (DDL privileges; used by migration tasks only)"
  type        = string
}

variable "app_db_username" {
  description = "PostgreSQL app username (DML privileges only; used by the ECS service)"
  type        = string
}

variable "skip_final_snapshot" {
  description = "Set to true for non-production environments to allow destroy without a final snapshot. Always false for production."
  type        = bool
  default     = false
}

variable "read_replica_count" {
  description = "Number of RDS read replicas to provision. Defaults to 0; increase independently without recreating primary."
  type        = number
  default     = 0
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days for the RDS postgresql log group. Use 30 for staging, 90 for production (SOC 2 minimum)."
  type        = number
  default     = 30
}

variable "migration_sg_id" {
  description = "ID of ecs_migration_sg; attached to the rotation Lambda so it can reach RDS on port 5432. Leave empty (default) to skip Secrets Manager rotation — used by preview environments."
  type        = string
  default     = ""
}

variable "secret_rotation_days" {
  description = "Number of days between automatic Secrets Manager password rotations"
  type        = number
  default     = 90
}
