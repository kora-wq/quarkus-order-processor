variable "name" {
  description = "Name prefix for KMS resources."
  type        = string
}

variable "account_id" {
  description = "AWS account ID (used in key policies)."
  type        = string
}

variable "region" {
  description = "AWS region (used for the CloudWatch Logs service principal)."
  type        = string
}

variable "keys" {
  description = <<-EOT
    Map of CMKs to create. Each key:
      description        - human-readable key description
      service_principals - extra AWS service principals allowed to use the key
                           (e.g. ["sns.amazonaws.com"])
      allow_logs         - allow the CloudWatch Logs service principal to use the key
  EOT
  type = map(object({
    description        = string
    service_principals = optional(list(string), [])
    allow_logs         = optional(bool, false)
  }))
}

variable "tags" {
  description = "Tags applied to all resources."
  type        = map(string)
  default     = {}
}
