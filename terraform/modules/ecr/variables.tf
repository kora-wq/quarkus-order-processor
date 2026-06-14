variable "name" {
  description = "ECR repository name."
  type        = string
}

variable "kms_key_arn" {
  description = "KMS key ARN used to encrypt images at rest."
  type        = string
}

variable "image_tag_mutability" {
  description = "IMMUTABLE or MUTABLE."
  type        = string
  default     = "IMMUTABLE"
}

variable "max_image_count" {
  description = "Number of most-recent tagged images to keep."
  type        = number
  default     = 20
}

variable "untagged_expiry_days" {
  description = "Days after which untagged images expire."
  type        = number
  default     = 14
}

variable "tags" {
  description = "Tags applied to all resources."
  type        = map(string)
  default     = {}
}
