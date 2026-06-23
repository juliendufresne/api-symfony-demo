output "cluster_arn" {
  description = "ARN of the ECS cluster"
  value       = aws_ecs_cluster.main.arn
}

output "service_name" {
  description = "Name of the ECS service"
  value       = aws_ecs_service.app.name
}

output "task_definition_arn" {
  description = "ARN of the latest ECS task definition (including revision)"
  value       = aws_ecs_task_definition.app.arn
}

output "target_group_arn" {
  description = "ARN of the ALB target group; attach host-based listener rules to this in environment configs"
  value       = aws_lb_target_group.app.arn
}

output "migration_task_execution_role_arn" {
  description = "ARN of the migration task execution role; pass as --overrides executionRoleArn to aws ecs run-task for migration tasks"
  value       = aws_iam_role.migration_task_execution.arn
}

output "bootstrap_task_execution_role_arn" {
  description = "ARN of the bootstrap task execution role; pass as --overrides executionRoleArn to aws ecs run-task for bootstrap tasks"
  value       = aws_iam_role.bootstrap_task_execution.arn
}

output "cluster_name" {
  description = "Name of the ECS cluster; used with aws ecs run-task --cluster"
  value       = aws_ecs_cluster.main.name
}

output "migrate_task_definition_arn" {
  description = "ARN of the migration task definition (including revision); pass to aws ecs run-task --task-definition"
  value       = aws_ecs_task_definition.migrate.arn
}

output "bootstrap_task_definition_arn" {
  description = "ARN of the bootstrap task definition (including revision); pass to aws ecs run-task --task-definition"
  value       = aws_ecs_task_definition.bootstrap.arn
}

output "schema_task_definition_arn" {
  description = "ARN of the schema task definition (including revision); used by preview deploy/destroy to create and drop per-PR schemas via admin credentials"
  value       = aws_ecs_task_definition.schema.arn
}

output "dbconsole_task_definition_arn" {
  description = "ARN of the dbconsole task definition; pass to aws ecs run-task --task-definition for ad-hoc database access via ECS Exec"
  value       = aws_ecs_task_definition.dbconsole.arn
}
