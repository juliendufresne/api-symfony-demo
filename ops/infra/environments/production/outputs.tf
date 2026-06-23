output "production_url" {
  description = "URL of the production environment"
  value       = "https://api.${var.domain}"
}

output "ecs_cluster_name" {
  description = "ECS cluster name; used with aws ecs run-task --cluster in deploy workflows"
  value       = module.ecs_production.cluster_name
}

output "migrate_task_definition_arn" {
  description = "ARN of the migration task definition; used with aws ecs run-task --task-definition"
  value       = module.ecs_production.migrate_task_definition_arn
}

output "bootstrap_task_definition_arn" {
  description = "ARN of the bootstrap task definition; used with aws ecs run-task --task-definition"
  value       = module.ecs_production.bootstrap_task_definition_arn
}

output "migration_task_execution_role_arn" {
  description = "ARN of the migration task execution role; used with aws ecs run-task --overrides"
  value       = module.ecs_production.migration_task_execution_role_arn
}

output "bootstrap_task_execution_role_arn" {
  description = "ARN of the bootstrap task execution role; used with aws ecs run-task --overrides"
  value       = module.ecs_production.bootstrap_task_execution_role_arn
}

output "ecs_service_name" {
  description = "ECS service name; used with aws ecs update-service in the deploy workflow"
  value       = module.ecs_production.service_name
}

output "app_task_definition_arn" {
  description = "ARN of the current app task definition; passed to aws ecs update-service --task-definition after migrations succeed"
  value       = module.ecs_production.task_definition_arn
}

output "public_subnet_ids_csv" {
  description = "Comma-separated public subnet IDs; used in aws ecs run-task --network-configuration for migration and bootstrap tasks"
  value       = join(",", data.terraform_remote_state.shared.outputs.public_subnet_ids)
}

output "ecs_migration_sg_id" {
  description = "ID of the ECS migration security group; used in aws ecs run-task --network-configuration"
  value       = data.terraform_remote_state.shared.outputs.ecs_migration_sg_id
}

output "dbconsole_task_definition_arn" {
  description = "ARN of the dbconsole task definition; pass to aws ecs run-task --task-definition for ad-hoc database access"
  value       = module.ecs_production.dbconsole_task_definition_arn
}
