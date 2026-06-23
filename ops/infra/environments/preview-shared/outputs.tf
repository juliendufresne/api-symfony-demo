# SSM parameter ARNs — consumed by the per-PR preview workspace via terraform_remote_state.
# The per-PR workspace passes these ARNs directly to the ECS module for the
# master/admin/bootstrap credential tiers (which are shared across all PRs).

output "ssm_db_url_parameter_name" {
  description = "SSM parameter name for the shared app-user DATABASE_URL; per-PR workspaces read this value and append ?options=--search_path%3Dpreview_N"
  value       = "/${var.project_name}/preview/DATABASE_URL"
}

output "ssm_admin_db_url_parameter_name" {
  description = "SSM parameter name for the shared admin-user ADMIN_DATABASE_URL; per-PR workspaces read this value and append ?options=--search_path%3Dpreview_N"
  value       = "/${var.project_name}/preview/ADMIN_DATABASE_URL"
}

output "ssm_master_db_url_parameter_arn" {
  description = "ARN of the shared MASTER_DATABASE_URL SSM parameter; passed to the bootstrap task execution role"
  value       = module.rds.ssm_master_db_url_parameter_arn
}

output "ssm_admin_db_password_parameter_arn" {
  description = "ARN of the shared DB_ROLE_ADMIN_PASSWORD SSM parameter; passed to the bootstrap task execution role"
  value       = module.rds.ssm_admin_db_password_parameter_arn
}

output "ssm_app_db_password_parameter_arn" {
  description = "ARN of the shared DB_ROLE_APP_PASSWORD SSM parameter; passed to the bootstrap task execution role"
  value       = module.rds.ssm_app_db_password_parameter_arn
}

output "app_db_username" {
  description = "PostgreSQL app role name (app_preview); passed as DB_ROLE_APP env var to migration and bootstrap tasks"
  value       = module.rds.app_db_username
}

output "admin_db_username" {
  description = "PostgreSQL admin username (admin_preview); informational — used by the bootstrap script to GRANT privileges"
  value       = module.rds.admin_db_username
}

output "bootstrap_cluster_name" {
  description = "Name of the ECS cluster for the preview bootstrap task; used locally during Phase 4 to run the initial database bootstrap"
  value       = aws_ecs_cluster.bootstrap.name
}

output "bootstrap_task_definition_arn" {
  description = "ARN of the preview bootstrap task definition; used locally during Phase 4 via aws ecs run-task"
  value       = aws_ecs_task_definition.bootstrap.arn
}

output "public_subnet_ids_csv" {
  description = "Comma-separated public subnet IDs; used in aws ecs run-task --network-configuration for the bootstrap task"
  value       = join(",", data.terraform_remote_state.shared.outputs.public_subnet_ids)
}

output "ecs_migration_sg_id" {
  description = "ID of the ECS migration security group; used in aws ecs run-task --network-configuration for the bootstrap task"
  value       = data.terraform_remote_state.shared.outputs.ecs_migration_sg_id
}

