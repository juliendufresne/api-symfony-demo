output "db_endpoint" {
  description = "Hostname of the RDS instance endpoint"
  value       = aws_db_instance.main.address
}

output "db_port" {
  description = "Port the RDS instance listens on"
  value       = aws_db_instance.main.port
}

output "db_name" {
  description = "Name of the PostgreSQL database"
  value       = aws_db_instance.main.db_name
}

output "ssm_db_url_parameter_arn" {
  description = "ARN of the app-user DATABASE_URL SSM parameter; pass to the ECS app task execution role"
  value       = aws_ssm_parameter.db_url.arn
}

output "ssm_admin_db_url_parameter_arn" {
  description = "ARN of the admin-user ADMIN_DATABASE_URL SSM parameter; pass to the migration task execution role only"
  value       = aws_ssm_parameter.admin_db_url.arn
}

output "ssm_master_db_url_parameter_arn" {
  description = "ARN of the master-user MASTER_DATABASE_URL SSM parameter; pass to the bootstrap task execution role only"
  value       = aws_ssm_parameter.master_db_url.arn
}

output "app_db_username" {
  description = "PostgreSQL app role name; pass as DB_ROLE_APP env var to migration and bootstrap tasks"
  value       = var.app_db_username
}

output "admin_db_username" {
  description = "PostgreSQL admin role name; informational — used by the bootstrap script to GRANT privileges"
  value       = var.admin_db_username
}

output "ssm_admin_db_password_parameter_arn" {
  description = "ARN of the DB_ROLE_ADMIN_PASSWORD SSM parameter; pass to the bootstrap task execution role so psql can CREATE ROLE admin_xxx"
  value       = aws_ssm_parameter.admin_db_password.arn
}

output "ssm_app_db_password_parameter_arn" {
  description = "ARN of the DB_ROLE_APP_PASSWORD SSM parameter; pass to the bootstrap task execution role so psql can CREATE ROLE app_xxx"
  value       = aws_ssm_parameter.app_db_password.arn
}

output "secret_db_url_arn" {
  description = "ARN of the Secrets Manager secret for app-user DATABASE_URL; pass as db_url_secret_arn to the ECS module. Empty string for preview environments (rotation disabled)."
  value       = local.enable_rotation ? aws_secretsmanager_secret.db_url[0].arn : ""
}

output "secret_admin_db_url_arn" {
  description = "ARN of the Secrets Manager secret for admin-user ADMIN_DATABASE_URL; pass as admin_db_url_secret_arn to the ECS module. Empty string for preview environments (rotation disabled)."
  value       = local.enable_rotation ? aws_secretsmanager_secret.admin_db_url[0].arn : ""
}
