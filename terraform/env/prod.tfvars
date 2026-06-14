environment = "prod"
aws_region  = "us-east-1"
owner       = "platform-team"
cost_center = "trading-platform"

# Networking — HA NAT (one per AZ), 3 AZs
vpc_cidr           = "10.30.0.0/16"
az_count           = 3
single_nat_gateway = false

# EKS — restrict API access to known CIDRs in prod
cluster_version                      = "1.31"
cluster_endpoint_public_access       = true
cluster_endpoint_public_access_cidrs = ["0.0.0.0/0"] # tighten to your VPN/CI egress
node_instance_types                  = ["m6i.xlarge"]
node_capacity_type                   = "ON_DEMAND"
node_desired_size                    = 3
node_min_size                        = 3
node_max_size                        = 10

cluster_admin_role_arns = [
  # "arn:aws:iam::111122223333:role/Admin",
]

# ECR
ecr_image_tag_mutability = "IMMUTABLE"
ecr_max_image_count      = 30

# Application
app_image_tag        = "REPLACE_WITH_GIT_SHA"
app_replicas         = 3
app_hpa_min_replicas = 3
app_hpa_max_replicas = 20
app_cpu_request      = "500m"
app_cpu_limit        = "2000m"
app_memory_request   = "384Mi"
app_memory_limit     = "768Mi"

# Ingress / TLS / WAF
enable_ingress      = true
ingress_host        = "orders.example.com"
acm_certificate_arn = "arn:aws:acm:us-east-1:111122223333:certificate/REPLACE_ME"
enable_waf          = true

# Observability
log_retention_days        = 90
enable_container_insights = true
