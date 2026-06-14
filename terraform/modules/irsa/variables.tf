variable "name" {
  description = "IAM role name."
  type        = string
}

variable "oidc_provider_arn" {
  description = "EKS OIDC provider ARN."
  type        = string
}

variable "oidc_provider" {
  description = "EKS OIDC provider URL (without https://)."
  type        = string
}

variable "namespace" {
  description = "Kubernetes namespace of the service account."
  type        = string
}

variable "service_account" {
  description = "Kubernetes service account name allowed to assume this role."
  type        = string
}

variable "inline_policy_json" {
  description = "Optional inline IAM policy document (JSON) attached to the role."
  type        = string
  default     = ""
}

variable "managed_policy_arns" {
  description = "Optional list of managed policy ARNs to attach."
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Tags applied to all resources."
  type        = map(string)
  default     = {}
}
