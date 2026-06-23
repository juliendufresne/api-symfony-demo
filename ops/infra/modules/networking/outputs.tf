output "vpc_id" {
  description = "ID of the VPC"
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "IDs of the two public subnets (multi-AZ)"
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "IDs of the two private subnets (multi-AZ; required by RDS DB subnet groups)"
  value       = aws_subnet.private[*].id
}

output "private_subnet_id" {
  description = "ID of the first private subnet (convenience alias for single-subnet consumers)"
  value       = aws_subnet.private[0].id
}

output "alb_arn" {
  description = "ARN of the shared Application Load Balancer"
  value       = aws_lb.main.arn
}

output "alb_dns_name" {
  description = "DNS name of the shared ALB (use as CNAME target for environment domains)"
  value       = aws_lb.main.dns_name
}

output "alb_listener_arn" {
  description = "ARN of the shared HTTPS listener; environment modules attach host-based routing rules to this"
  value       = aws_lb_listener.https.arn
}

output "ecs_sg_id" {
  description = "ID of the ECS task security group"
  value       = aws_security_group.ecs_task.id
}

output "ecs_migration_sg_id" {
  description = "ID of the ECS migration security group (attach to bootstrap and migration tasks only — never to the ECS service)"
  value       = aws_security_group.ecs_migration.id
}

output "rds_sg_id" {
  description = "ID of the RDS security group"
  value       = aws_security_group.rds.id
}

