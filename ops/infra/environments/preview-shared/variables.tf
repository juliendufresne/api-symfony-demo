variable "project_name" {
  description = "Project name matching the infra/main deployment; used to prefix resource names"
  type        = string
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "tf_state_bucket" {
  description = "S3 bucket for Terraform remote state; used to read infra/main outputs via terraform_remote_state"
  type        = string
}


