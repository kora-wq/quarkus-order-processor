variable "name" {
  description = "Application name / resource prefix."
  type        = string
}

variable "namespace" {
  description = "Kubernetes namespace for the application."
  type        = string
}

variable "service_account_name" {
  description = "Service account name for the application."
  type        = string
  default     = "order-processor"
}

variable "app_role_arn" {
  description = "IAM role ARN (IRSA) annotated on the service account."
  type        = string
}

variable "image" {
  description = "Fully-qualified container image (repo:tag)."
  type        = string
}

variable "replicas" {
  description = "Baseline replica count."
  type        = number
  default     = 3
}

variable "hpa_min_replicas" {
  description = "HPA minimum replicas."
  type        = number
  default     = 3
}

variable "hpa_max_replicas" {
  description = "HPA maximum replicas."
  type        = number
  default     = 20
}

variable "cpu_request" {
  type    = string
  default = "500m"
}

variable "cpu_limit" {
  type    = string
  default = "2000m"
}

variable "memory_request" {
  type    = string
  default = "384Mi"
}

variable "memory_limit" {
  type    = string
  default = "768Mi"
}

variable "config_env" {
  description = "Non-sensitive environment variables rendered into the ConfigMap."
  type        = map(string)
  default     = {}
}

variable "secret_env" {
  description = "Sensitive environment variables rendered into the Secret."
  type        = map(string)
  default     = {}
  sensitive   = true
}

variable "container_port" {
  description = "Container HTTP port."
  type        = number
  default     = 8080
}

# ── Ingress / TLS / WAF ────────────────────────────────────────────────────────
variable "enable_ingress" {
  description = "Create an ALB Ingress."
  type        = bool
  default     = true
}

variable "ingress_host" {
  description = "Hostname for the Ingress rule (empty = no host match)."
  type        = string
  default     = ""
}

variable "acm_certificate_arn" {
  description = "ACM certificate ARN for HTTPS."
  type        = string
  default     = ""
}

variable "enable_waf" {
  description = "Create a WAFv2 web ACL and associate it with the ALB."
  type        = bool
  default     = true
}

variable "region" {
  description = "AWS region (for WAF scope/tags)."
  type        = string
}

variable "tags" {
  description = "Tags applied to AWS resources created here (e.g. WAF)."
  type        = map(string)
  default     = {}
}
