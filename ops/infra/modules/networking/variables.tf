variable "vpc_cidr" {
  description = "CIDR block for the VPC (e.g. 10.0.0.0/16)"
  type        = string
  default     = "10.0.0.0/16"
}

variable "aws_region" {
  description = "AWS region in which to create networking resources"
  type        = string
}

variable "project_name" {
  description = "Short name for the project; used to prefix resource names"
  type        = string
}

variable "acm_certificate_arn" {
  description = <<-EOT
    ARN of the ACM certificate to attach to the shared HTTPS listener.
    The certificate (e.g. *.devdomain.com wildcard) must be provisioned separately
    via DNS validation through Cloudflare before this module can be applied —
    Terraform cannot automate Cloudflare DNS record creation within the ACM issuance
    flow when Cloudflare is the DNS provider.
  EOT
  type        = string
  default     = ""
}

variable "production_domain" {
  description = "Production apex domain (e.g. example.com); used as a fallback ACM certificate lookup when acm_certificate_arn is not provided"
  type        = string
}

variable "dev_domain" {
  description = "Development/staging domain (e.g. dev.example.com); used for wildcard ALB host-based routing"
  type        = string
}

