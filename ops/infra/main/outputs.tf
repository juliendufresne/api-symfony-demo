# Networking outputs — consumed by environment configs via terraform_remote_state

output "vpc_id" {
  description = "ID of the VPC"
  value       = module.networking.vpc_id
}

output "public_subnet_ids" {
  description = "IDs of the public subnets (multi-AZ)"
  value       = module.networking.public_subnet_ids
}

output "private_subnet_ids" {
  description = "IDs of the private subnets (multi-AZ; required by RDS)"
  value       = module.networking.private_subnet_ids
}

output "private_subnet_id" {
  description = "ID of the first private subnet (convenience alias)"
  value       = module.networking.private_subnet_id
}

output "alb_arn" {
  description = "ARN of the shared Application Load Balancer"
  value       = module.networking.alb_arn
}

output "alb_dns_name" {
  description = "DNS name of the shared ALB (use as CNAME target for environment domains)"
  value       = module.networking.alb_dns_name
}

output "alb_listener_arn" {
  description = "ARN of the shared HTTPS listener; environment configs attach host-based routing rules to this"
  value       = module.networking.alb_listener_arn
}

output "ecs_sg_id" {
  description = "ID of the ECS task security group"
  value       = module.networking.ecs_sg_id
}

output "ecs_migration_sg_id" {
  description = "ID of the ECS migration security group; attach to bootstrap and migration run-task calls only"
  value       = module.networking.ecs_migration_sg_id
}

output "rds_sg_id" {
  description = "ID of the RDS security group"
  value       = module.networking.rds_sg_id
}

# ECR outputs — consumed by environment configs via terraform_remote_state

output "ecr_repository_url" {
  description = "Full URI of the ECR repository"
  value       = module.ecr.repository_url
}

output "ecr_repository_arn" {
  description = "ARN of the ECR repository"
  value       = module.ecr.repository_arn
}
