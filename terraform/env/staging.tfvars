environment = "staging"
aws_region  = "us-east-1"
owner       = "platform-team"
cost_center = "trading-platform"

# Networking — HA NAT (one per AZ)
vpc_cidr           = "10.20.0.0/16"
az_count           = 3
single_nat_gateway = false

# EKS
cluster_version     = "1.31"
node_instance_types = ["m6i.large"]
node_capacity_type  = "ON_DEMAND"
node_desired_size   = 3
node_min_size       = 2
node_max_size       = 6

cluster_admin_role_arns = [
  # "arn:aws:iam::111122223333:role/Admin",
]

# ECR
ecr_image_tag_mutability = "IMMUTABLE"

# Application
app_image_tag        = "staging-latest"
app_replicas         = 2
app_hpa_min_replicas = 2
app_hpa_max_replicas = 8
app_cpu_request      = "300m"
app_cpu_limit        = "1500m"
app_memory_request   = "384Mi"
app_memory_limit     = "640Mi"

# Ingress / TLS / WAF
enable_ingress      = true
ingress_host        = "orders.staging.example.com"
acm_certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/REPLACE_ME"
enable_waf          = true

# Observability
log_retention_days        = 30
enable_container_insights = true
