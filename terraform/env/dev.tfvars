environment = "dev"
aws_region  = "us-east-1"
owner       = "platform-team"
cost_center = "trading-platform"

# Networking — single NAT to save cost in dev
vpc_cidr           = "10.10.0.0/16"
az_count           = 2
single_nat_gateway = true

# EKS — small, SPOT-friendly
cluster_version     = "1.31"
node_instance_types = ["m6i.large"]
node_capacity_type  = "SPOT"
node_desired_size   = 2
node_min_size       = 2
node_max_size       = 4

cluster_admin_role_arns = [
  # "arn:aws:iam::111122223333:role/Admin",
]

# ECR — mutable tags for fast dev iteration
ecr_image_tag_mutability = "MUTABLE"

# Application
app_image_tag        = "latest"
app_replicas         = 2
app_hpa_min_replicas = 2
app_hpa_max_replicas = 4
app_cpu_request      = "250m"
app_cpu_limit        = "1000m"
app_memory_request   = "256Mi"
app_memory_limit     = "512Mi"

# Ingress / TLS / WAF
enable_ingress      = true
ingress_host        = "orders.dev.example.com"
acm_certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/REPLACE_ME"
enable_waf          = false

# Observability
log_retention_days        = 14
enable_container_insights = true
