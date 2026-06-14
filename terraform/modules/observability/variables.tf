variable "name" {
  description = "Name prefix for observability resources."
  type        = string
}

variable "cluster_name" {
  description = "EKS cluster name."
  type        = string
}

variable "app_namespace" {
  description = "Application namespace (for the log group name)."
  type        = string
}

variable "kms_key_arn" {
  description = "KMS key ARN for encrypting the log group."
  type        = string
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days."
  type        = number
  default     = 30
}

variable "enable_container_insights" {
  description = "Install the amazon-cloudwatch-observability EKS add-on (Container Insights)."
  type        = bool
  default     = true
}

variable "oidc_provider_arn" {
  description = "EKS OIDC provider ARN (for the CloudWatch agent IRSA role)."
  type        = string
}

variable "oidc_provider" {
  description = "EKS OIDC provider URL (without https://)."
  type        = string
}

variable "tags" {
  description = "Tags applied to all resources."
  type        = map(string)
  default     = {}
}
