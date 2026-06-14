output "app_log_group_name" {
  description = "CloudWatch log group name for the application."
  value       = aws_cloudwatch_log_group.app.name
}

output "app_iam_policy_json" {
  description = "IAM policy (JSON) granting the app log + X-Ray write access."
  value       = data.aws_iam_policy_document.app.json
}
