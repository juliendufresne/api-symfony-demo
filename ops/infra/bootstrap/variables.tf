variable "aws_region" {
  description = "AWS region in which to create bootstrap resources"
  type        = string
}

variable "project_name" {
  description = "Short name for the project; used to prefix resource names"
  type        = string
}

variable "github_owner" {
  description = "GitHub organisation or user that owns the repository (used to scope the OIDC trust policy)"
  type        = string
}

variable "github_repo" {
  description = "GitHub repository name (without owner prefix; used to scope the OIDC trust policy)"
  type        = string
}
