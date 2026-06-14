# ---------------------------------------------------------------------------
# Root outputs
# ---------------------------------------------------------------------------

output "region" {
  description = "AWS region."
  value       = local.region
}

output "vpc_id" {
  description = "VPC ID."
  value       = module.networking.vpc_id
}

output "private_subnet_ids" {
  description = "Private subnet IDs."
  value       = module.networking.private_subnet_ids
}

output "public_subnet_ids" {
  description = "Public subnet IDs."
  value       = module.networking.public_subnet_ids
}

output "ecr_repository_url" {
  description = "ECR repository URL to push the application image to."
  value       = module.ecr.repository_url
}

output "cluster_name" {
  description = "EKS cluster name."
  value       = module.eks.cluster_name
}

output "cluster_endpoint" {
  description = "EKS cluster API endpoint."
  value       = module.eks.cluster_endpoint
}

output "cluster_oidc_provider_arn" {
  description = "OIDC provider ARN used for IRSA."
  value       = module.eks.oidc_provider_arn
}

output "configure_kubectl" {
  description = "Command to configure kubectl for this cluster."
  value       = "aws eks update-kubeconfig --region ${local.region} --name ${module.eks.cluster_name}"
}

output "order_created_topic_arn" {
  description = "SNS topic ARN for OrderCreated events."
  value       = module.messaging.order_created_topic_arn
}

output "order_results_topic_arn" {
  description = "SNS topic ARN for OrderExecuted/OrderRejected events."
  value       = module.messaging.order_results_topic_arn
}

output "order_events_queue_url" {
  description = "SQS queue URL consumed by the application."
  value       = module.messaging.order_events_queue_url
}

output "order_events_queue_name" {
  description = "SQS queue name consumed by the application."
  value       = module.messaging.order_events_queue_name
}

output "app_role_arn" {
  description = "IAM role ARN assumed by the application service account (IRSA)."
  value       = module.app_irsa.role_arn
}

output "app_ingress_hostname" {
  description = "ALB hostname for the application ingress (populated once the ALB is provisioned)."
  value       = try(module.app.ingress_hostname, null)
}
