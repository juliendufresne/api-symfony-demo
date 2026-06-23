output "repository_url" {
  description = "Full URI of the ECR repository (e.g. 123456789.dkr.ecr.region.amazonaws.com/project-name)"
  value       = aws_ecr_repository.main.repository_url
}

output "repository_arn" {
  description = "ARN of the ECR repository"
  value       = aws_ecr_repository.main.arn
}

output "registry_id" {
  description = "AWS account ID associated with the ECR registry"
  value       = aws_ecr_repository.main.registry_id
}
