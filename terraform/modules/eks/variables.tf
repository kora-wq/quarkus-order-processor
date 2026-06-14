variable "name" {
  description = "EKS cluster name."
  type        = string
}

variable "cluster_version" {
  description = "Kubernetes version."
  type        = string
}

variable "vpc_id" {
  description = "VPC ID hosting the cluster."
  type        = string
}

variable "subnet_ids" {
  description = "Private subnet IDs for nodes and the control plane ENIs."
  type        = list(string)
}

variable "endpoint_public_access" {
  description = "Enable the public API endpoint."
  type        = bool
  default     = true
}

variable "endpoint_public_access_cidrs" {
  description = "CIDRs allowed to reach the public API endpoint."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "secrets_kms_key_arn" {
  description = "KMS key ARN for envelope encryption of Kubernetes secrets."
  type        = string
}

variable "instance_types" {
  description = "Managed node group instance types."
  type        = list(string)
}

variable "capacity_type" {
  description = "ON_DEMAND or SPOT."
  type        = string
  default     = "ON_DEMAND"
}

variable "desired_size" {
  description = "Desired node count."
  type        = number
}

variable "min_size" {
  description = "Minimum node count."
  type        = number
}

variable "max_size" {
  description = "Maximum node count."
  type        = number
}

variable "admin_role_arns" {
  description = "IAM role ARNs granted cluster-admin via access entries."
  type        = list(string)
  default     = []
}

variable "log_retention_days" {
  description = "Retention for the control-plane CloudWatch log group."
  type        = number
  default     = 30
}

variable "tags" {
  description = "Tags applied to all resources."
  type        = map(string)
  default     = {}
}
