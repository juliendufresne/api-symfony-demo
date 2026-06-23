variable "project_name" {
  description = "Short name for the project; used to prefix resource names and locate shared state"
  type        = string
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-east-1"
}

variable "acm_certificate_arn" {
  description = "ARN of pre-created ACM wildcard certificate (*.devdomain.com). Must be DNS-validated via Cloudflare before running this module."
  type        = string
}

variable "production_domain" {
  description = "Production apex domain (e.g. domain.com)"
  type        = string
}

variable "dev_domain" {
  description = "Development/staging domain (e.g. devdomain.com)"
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC"
  type        = string
  default     = "10.0.0.0/16"
}
