# ---------------------------------------------------------------------------
# Global / naming
# ---------------------------------------------------------------------------

variable "name_prefix" {
  description = "Prefix applied to all resource names."
  type        = string
  default     = "stock-order-processor"
}

variable "environment" {
  description = "Deployment environment (dev | staging | prod)."
  type        = string

  validation {
    condition     = contains(["dev", "staging", "prod"], var.environment)
    error_message = "environment must be one of: dev, staging, prod."
  }
}

variable "aws_region" {
  description = "AWS region to deploy into."
  type        = string
  default     = "us-east-1"
}

variable "owner" {
  description = "Owning team or individual, recorded in tags."
  type        = string
  default     = "platform-team"
}

variable "cost_center" {
  description = "Cost center recorded in tags."
  type        = string
  default     = "trading-platform"
}

variable "additional_tags" {
  description = "Extra tags merged into the common tag set."
  type        = map(string)
  default     = {}
}

# ---------------------------------------------------------------------------
# Networking
# ---------------------------------------------------------------------------

variable "vpc_cidr" {
  description = "CIDR block for the VPC."
  type        = string
  default     = "10.0.0.0/16"
}

variable "az_count" {
  description = "Number of Availability Zones to spread subnets across."
  type        = number
  default     = 3

  validation {
    condition     = var.az_count >= 2 && var.az_count <= 4
    error_message = "az_count must be between 2 and 4."
  }
}

variable "single_nat_gateway" {
  description = "Use a single NAT gateway (cheaper, dev) instead of one per AZ (HA, prod)."
  type        = bool
  default     = false
}

# ---------------------------------------------------------------------------
# ECR
# ---------------------------------------------------------------------------

variable "ecr_image_tag_mutability" {
  description = "ECR tag mutability (IMMUTABLE for prod, MUTABLE for dev convenience)."
  type        = string
  default     = "IMMUTABLE"

  validation {
    condition     = contains(["IMMUTABLE", "MUTABLE"], var.ecr_image_tag_mutability)
    error_message = "ecr_image_tag_mutability must be IMMUTABLE or MUTABLE."
  }
}

variable "ecr_max_image_count" {
  description = "Number of most-recent tagged images to retain."
  type        = number
  default     = 20
}

variable "ecr_untagged_expiry_days" {
  description = "Days after which untagged images are expired."
  type        = number
  default     = 14
}

# ---------------------------------------------------------------------------
# EKS
# ---------------------------------------------------------------------------

variable "cluster_version" {
  description = "Kubernetes version for the EKS control plane."
  type        = string
  default     = "1.31"
}

variable "cluster_endpoint_public_access" {
  description = "Whether the EKS public API endpoint is enabled."
  type        = bool
  default     = true
}

variable "cluster_endpoint_public_access_cidrs" {
  description = "CIDRs allowed to reach the public API endpoint. Tighten for prod."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "node_instance_types" {
  description = "Instance types for the managed node group."
  type        = list(string)
  default     = ["m6i.large"]
}

variable "node_capacity_type" {
  description = "ON_DEMAND or SPOT for the managed node group."
  type        = string
  default     = "ON_DEMAND"

  validation {
    condition     = contains(["ON_DEMAND", "SPOT"], var.node_capacity_type)
    error_message = "node_capacity_type must be ON_DEMAND or SPOT."
  }
}

variable "node_desired_size" {
  description = "Desired node count."
  type        = number
  default     = 3
}

variable "node_min_size" {
  description = "Minimum node count."
  type        = number
  default     = 2
}

variable "node_max_size" {
  description = "Maximum node count."
  type        = number
  default     = 6
}

variable "cluster_admin_role_arns" {
  description = "IAM role ARNs granted cluster-admin via EKS access entries."
  type        = list(string)
  default     = []
}

# ---------------------------------------------------------------------------
# Messaging
# ---------------------------------------------------------------------------

variable "sqs_max_receive_count" {
  description = "Max receives before a message is moved to the DLQ."
  type        = number
  default     = 5
}

variable "sqs_visibility_timeout_seconds" {
  description = "SQS visibility timeout. Should exceed the app's processing timeout."
  type        = number
  default     = 60
}

variable "sqs_message_retention_seconds" {
  description = "How long messages are retained in the main queues."
  type        = number
  default     = 345600 # 4 days
}

variable "sns_raw_message_delivery" {
  description = "Enable SNS raw message delivery to SQS (skips the SNS envelope)."
  type        = bool
  default     = false
}

# ---------------------------------------------------------------------------
# Application
# ---------------------------------------------------------------------------

variable "app_namespace" {
  description = "Kubernetes namespace for the application."
  type        = string
  default     = "order-processor"
}

variable "app_image_tag" {
  description = "Container image tag to deploy (e.g. a git SHA). Pushed to the ECR repo created here."
  type        = string
  default     = "latest"
}

variable "app_replicas" {
  description = "Baseline replica count (HPA overrides at runtime)."
  type        = number
  default     = 3
}

variable "app_hpa_min_replicas" {
  description = "HPA minimum replicas."
  type        = number
  default     = 3
}

variable "app_hpa_max_replicas" {
  description = "HPA maximum replicas."
  type        = number
  default     = 20
}

variable "app_cpu_request" {
  description = "CPU request per pod."
  type        = string
  default     = "500m"
}

variable "app_cpu_limit" {
  description = "CPU limit per pod."
  type        = string
  default     = "2000m"
}

variable "app_memory_request" {
  description = "Memory request per pod."
  type        = string
  default     = "384Mi"
}

variable "app_memory_limit" {
  description = "Memory limit per pod."
  type        = string
  default     = "768Mi"
}

variable "app_extra_secrets" {
  description = "Additional sensitive key/value pairs injected into the app Secret."
  type        = map(string)
  default     = {}
  sensitive   = true
}

# ---------------------------------------------------------------------------
# Ingress / TLS / WAF
# ---------------------------------------------------------------------------

variable "enable_ingress" {
  description = "Create an ALB Ingress for the application."
  type        = bool
  default     = true
}

variable "ingress_host" {
  description = "Hostname for the ALB Ingress (e.g. orders.example.com). Empty = host-less rule."
  type        = string
  default     = ""
}

variable "acm_certificate_arn" {
  description = "ACM certificate ARN for HTTPS on the ALB. Required when enable_ingress is true."
  type        = string
  default     = ""
}

variable "enable_waf" {
  description = "Create and associate a WAFv2 web ACL with the ALB."
  type        = bool
  default     = true
}

# ---------------------------------------------------------------------------
# Observability
# ---------------------------------------------------------------------------

variable "log_retention_days" {
  description = "CloudWatch log retention in days."
  type        = number
  default     = 30
}

variable "enable_container_insights" {
  description = "Enable CloudWatch Container Insights for the cluster."
  type        = bool
  default     = true
}
