output "preview_url" {
  description = "URL of the preview environment for this PR"
  value       = "https://pr-${var.pr_number}-api.${var.dev_domain}"
}

output "ecs_cluster_name" {
  description = "ECS cluster name; used with aws ecs run-task --cluster in deploy workflows"
  value       = module.ecs_preview.cluster_name
}

output "migrate_task_definition_arn" {
  description = "ARN of the migration task definition; used with aws ecs run-task --task-definition"
  value       = module.ecs_preview.migrate_task_definition_arn
}

output "bootstrap_task_definition_arn" {
  description = "ARN of the bootstrap task definition; used with aws ecs run-task --task-definition"
  value       = module.ecs_preview.bootstrap_task_definition_arn
}

output "migration_task_execution_role_arn" {
  description = "ARN of the migration task execution role; used with aws ecs run-task --overrides"
  value       = module.ecs_preview.migration_task_execution_role_arn
}

output "bootstrap_task_execution_role_arn" {
  description = "ARN of the bootstrap task execution role; used with aws ecs run-task --overrides"
  value       = module.ecs_preview.bootstrap_task_execution_role_arn
}

output "ecs_service_name" {
  description = "ECS service name; used with aws ecs update-service in the deploy workflow"
  value       = module.ecs_preview.service_name
}

output "app_task_definition_arn" {
  description = "ARN of the current app task definition; passed to aws ecs update-service --task-definition after migrations succeed"
  value       = module.ecs_preview.task_definition_arn
}

output "public_subnet_ids_csv" {
  description = "Comma-separated public subnet IDs; used in aws ecs run-task --network-configuration for migration and bootstrap tasks"
  value       = join(",", data.terraform_remote_state.shared.outputs.public_subnet_ids)
}

output "ecs_migration_sg_id" {
  description = "ID of the ECS migration security group; used in aws ecs run-task --network-configuration"
  value       = data.terraform_remote_state.shared.outputs.ecs_migration_sg_id
}

output "schema_task_definition_arn" {
  description = "ARN of the schema task definition; used by deploy/destroy workflows to create and drop per-PR schemas via admin credentials (no master required)"
  value       = module.ecs_preview.schema_task_definition_arn
}
