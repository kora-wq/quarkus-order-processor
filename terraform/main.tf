# ===========================================================================
# Stock Order Processor — root module
#
# Wires the platform together for a single environment (selected via tfvars):
#
#   networking -> kms -> {ecr, eks, messaging, observability}
#   eks -> {alb-controller, irsa roles} -> app
#
# Apply with:
#   terraform init  -backend-config=env/<env>.backend.hcl
#   terraform apply -var-file=env/<env>.tfvars
# ===========================================================================

# ── Encryption keys (created first; referenced by most other modules) ──────────
module "kms" {
  source = "./modules/kms"

  name       = local.name
  account_id = local.account_id
  region     = local.region

  keys = {
    eks = {
      description = "EKS secrets envelope encryption for ${local.name}"
    }
    ecr = {
      description = "ECR image encryption for ${local.name}"
    }
    messaging = {
      description        = "SNS/SQS encryption for ${local.name}"
      service_principals = ["sns.amazonaws.com"]
    }
    logs = {
      description = "CloudWatch Logs encryption for ${local.name}"
      allow_logs  = true
    }
  }

  tags = local.common_tags
}

# ── Networking ────────────────────────────────────────────────────────────────
module "networking" {
  source = "./modules/networking"

  name               = local.name
  cluster_name       = local.name
  vpc_cidr           = var.vpc_cidr
  azs                = local.azs
  single_nat_gateway = var.single_nat_gateway

  tags = local.common_tags
}

# ── Container registry ────────────────────────────────────────────────────────
module "ecr" {
  source = "./modules/ecr"

  name                 = var.name_prefix
  kms_key_arn          = module.kms.key_arns["ecr"]
  image_tag_mutability = var.ecr_image_tag_mutability
  max_image_count      = var.ecr_max_image_count
  untagged_expiry_days = var.ecr_untagged_expiry_days

  tags = local.common_tags
}

# ── EKS cluster ───────────────────────────────────────────────────────────────
module "eks" {
  source = "./modules/eks"

  name            = local.name
  cluster_version = var.cluster_version

  vpc_id     = module.networking.vpc_id
  subnet_ids = module.networking.private_subnet_ids

  endpoint_public_access       = var.cluster_endpoint_public_access
  endpoint_public_access_cidrs = var.cluster_endpoint_public_access_cidrs

  secrets_kms_key_arn = module.kms.key_arns["eks"]

  instance_types = var.node_instance_types
  capacity_type  = var.node_capacity_type
  desired_size   = var.node_desired_size
  min_size       = var.node_min_size
  max_size       = var.node_max_size

  admin_role_arns    = var.cluster_admin_role_arns
  log_retention_days = var.log_retention_days

  tags = local.common_tags
}

# ── Messaging (SNS/SQS) ───────────────────────────────────────────────────────
module "messaging" {
  source = "./modules/messaging"

  name        = local.name
  kms_key_arn = module.kms.key_arns["messaging"]
  kms_key_id  = module.kms.key_ids["messaging"]

  max_receive_count          = var.sqs_max_receive_count
  visibility_timeout_seconds = var.sqs_visibility_timeout_seconds
  message_retention_seconds  = var.sqs_message_retention_seconds
  raw_message_delivery       = var.sns_raw_message_delivery

  tags = local.common_tags
}

# ── Observability ─────────────────────────────────────────────────────────────
module "observability" {
  source = "./modules/observability"

  name                      = local.name
  cluster_name              = module.eks.cluster_name
  app_namespace             = var.app_namespace
  kms_key_arn               = module.kms.key_arns["logs"]
  log_retention_days        = var.log_retention_days
  enable_container_insights = var.enable_container_insights

  oidc_provider_arn = module.eks.oidc_provider_arn
  oidc_provider     = module.eks.oidc_provider

  tags = local.common_tags
}

# ── AWS Load Balancer Controller ──────────────────────────────────────────────
module "alb_controller" {
  source = "./modules/alb-controller"

  name         = local.name
  cluster_name = module.eks.cluster_name
  region       = local.region
  vpc_id       = module.networking.vpc_id

  oidc_provider_arn = module.eks.oidc_provider_arn
  oidc_provider     = module.eks.oidc_provider

  tags = local.common_tags
}

# ── Application IRSA role (messaging + observability least-privilege) ──────────
data "aws_iam_policy_document" "app_combined" {
  source_policy_documents = [
    module.messaging.app_iam_policy_json,
    module.observability.app_iam_policy_json,
  ]
}

module "app_irsa" {
  source = "./modules/irsa"

  name              = "${local.name}-app"
  oidc_provider_arn = module.eks.oidc_provider_arn
  oidc_provider     = module.eks.oidc_provider
  namespace         = var.app_namespace
  service_account   = "order-processor"

  inline_policy_json = data.aws_iam_policy_document.app_combined.json

  tags = local.common_tags
}

# ── Application workload ───────────────────────────────────────────────────────
module "app" {
  source = "./modules/app"

  name                 = local.name
  namespace            = var.app_namespace
  service_account_name = "order-processor"
  app_role_arn         = module.app_irsa.role_arn

  image    = "${module.ecr.repository_url}:${var.app_image_tag}"
  replicas = var.app_replicas

  hpa_min_replicas = var.app_hpa_min_replicas
  hpa_max_replicas = var.app_hpa_max_replicas

  cpu_request    = var.app_cpu_request
  cpu_limit      = var.app_cpu_limit
  memory_request = var.app_memory_request
  memory_limit   = var.app_memory_limit

  # Non-sensitive config wired to the Terraform-created topics/queues.
  config_env = {
    QUARKUS_PROFILE                     = "prod"
    QUARKUS_HTTP_PORT                   = "8080"
    QUARKUS_SNS_AWS_REGION              = local.region
    QUARKUS_SQS_AWS_REGION              = local.region
    QUARKUS_SNS_AWS_CREDENTIALS_TYPE    = "default"
    QUARKUS_SQS_AWS_CREDENTIALS_TYPE    = "default"
    QUARKUS_SNS_DEVSERVICES_ENABLED     = "false"
    QUARKUS_SQS_DEVSERVICES_ENABLED     = "false"
    ORDER_MESSAGING_TOPIC_NAME          = "${local.name}-order-created"
    ORDER_MESSAGING_QUEUE_NAME          = module.messaging.order_events_queue_name
    ORDER_MESSAGING_CONSUMER_ENABLED    = "true"
    ORDER_SERVICE_MAX_NOTIONAL_VALUE    = "1000000.0"
    ORDER_SERVICE_MOCK_BALANCE_PER_USER = "500000.0"
    QUARKUS_OTEL_RESOURCE_ATTRIBUTES    = "service.name=quarkus-order-processor,deployment.environment=${var.environment}"
    JAVA_OPTS_APPEND                    = "-Dquarkus.http.host=0.0.0.0 -Djava.util.logging.manager=org.jboss.logmanager.LogManager -XX:+UseContainerSupport -XX:MaxRAMPercentage=70.0"
  }

  secret_env = var.app_extra_secrets

  enable_ingress      = var.enable_ingress
  ingress_host        = var.ingress_host
  acm_certificate_arn = var.acm_certificate_arn
  enable_waf          = var.enable_waf
  region              = local.region

  tags = local.common_tags

  # The ALB controller must exist before the Ingress can be reconciled.
  depends_on = [module.alb_controller]
}
