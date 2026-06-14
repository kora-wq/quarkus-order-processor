output "role_arn" {
  description = "IAM role ARN used by the AWS Load Balancer Controller."
  value       = aws_iam_role.controller.arn
}

output "helm_release_name" {
  description = "Helm release name."
  value       = helm_release.controller.name
}
