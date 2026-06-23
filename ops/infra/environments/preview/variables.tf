variable "pr_number" {
  description = "Pull request number used to name preview resources"
  type        = string
}

variable "image_uri" {
  description = "Full ECR image URI including tag (e.g. 123456789.dkr.ecr.us-east-1.amazonaws.com/myapp:pr-42)"
  type        = string
}

variable "dev_domain" {
  description = "Base domain for preview URLs (e.g. devdomain.com)"
  type        = string
}

variable "replica_count" {
  description = "Number of ECS task replicas (overridable per PR via TF_VAR_replica_count, defaults to 1)"
  type        = number
  default     = 1
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "cloudflare_zone_id" {
  description = "Cloudflare zone ID for the dev domain"
  type        = string
  sensitive   = true
}

variable "cloudflare_api_token" {
  description = "Cloudflare API token with DNS edit permissions"
  type        = string
  sensitive   = true
}

variable "tf_state_bucket" {
  description = "S3 bucket for Terraform remote state; used to read infra/main outputs via terraform_remote_state"
  type        = string
}

variable "project_name" {
  description = "Project name matching the infra/main deployment; used to locate shared resources"
  type        = string
}
