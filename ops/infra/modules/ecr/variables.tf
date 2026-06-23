variable "project_name" {
  description = "Short name for the project; used as the ECR repository name"
  type        = string
}

variable "image_tag_mutability" {
  description = "Tag mutability for the ECR repository. Defaults to 'IMMUTABLE' (prevents tag overwrite, supply-chain safety). Set to 'MUTABLE' explicitly for dev/preview environments that need rolling tags."
  type        = string
  default     = "IMMUTABLE"

  validation {
    condition     = contains(["MUTABLE", "IMMUTABLE"], var.image_tag_mutability)
    error_message = "image_tag_mutability must be 'MUTABLE' or 'IMMUTABLE'."
  }
}

variable "image_scan_on_push" {
  description = "Enable ECR basic image scanning on each push"
  type        = bool
  default     = true
}

variable "encryption_type" {
  description = "Encryption type for the ECR repository. Use 'AES256' (default, AWS-managed) or 'KMS' (customer-managed KMS key via kms_key_id)."
  type        = string
  default     = "AES256"

  validation {
    condition     = contains(["AES256", "KMS"], var.encryption_type)
    error_message = "encryption_type must be 'AES256' or 'KMS'."
  }
}

variable "kms_key_id" {
  description = "ARN of the KMS key to use when encryption_type is 'KMS'. Ignored when encryption_type is 'AES256'."
  type        = string
  default     = null
}
