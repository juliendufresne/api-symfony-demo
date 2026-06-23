variable "image_uri" {
  description = "Full ECR image URI including tag (e.g. 123456789.dkr.ecr.us-east-1.amazonaws.com/myapp:v1.2.3)"
  type        = string
}

variable "domain" {
  description = "Production base domain (e.g. domain.com); production at api.domain.com"
  type        = string
}

variable "replica_count" {
  description = "Minimum number of ECS task replicas; also the minimum for auto-scaling"
  type        = number
  default     = 2
}

variable "worker_num" {
  description = "FrankenPHP workers per container. Rule of thumb: vCPU x 4 for I/O-bound workloads. See docs/306-production-tuning.md."
  type        = number
  default     = 4
}

variable "max_replica_count" {
  description = "Maximum number of ECS tasks for auto-scaling (horizontal scaling via ECS task count)"
  type        = number
  default     = 4
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "cloudflare_zone_id" {
  description = "Cloudflare zone ID for the production domain"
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

variable "alert_email" {
  description = "Email for CloudWatch alarm notifications; leave empty to disable subscriptions"
  type        = string
  default     = ""
}
