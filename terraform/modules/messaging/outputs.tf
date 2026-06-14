output "order_created_topic_arn" {
  description = "SNS topic ARN for OrderCreated events."
  value       = aws_sns_topic.this["created"].arn
}

output "order_results_topic_arn" {
  description = "SNS topic ARN for OrderResults events."
  value       = aws_sns_topic.this["results"].arn
}

output "order_events_queue_url" {
  description = "URL of the SQS queue consumed by the app."
  value       = aws_sqs_queue.main["created"].id
}

output "order_events_queue_name" {
  description = "Name of the SQS queue consumed by the app."
  value       = aws_sqs_queue.main["created"].name
}

output "order_events_queue_arn" {
  description = "ARN of the SQS queue consumed by the app."
  value       = aws_sqs_queue.main["created"].arn
}

output "order_results_queue_url" {
  description = "URL of the SQS results queue."
  value       = aws_sqs_queue.main["results"].id
}

output "app_iam_policy_json" {
  description = "Least-privilege IAM policy (JSON) for the application IRSA role."
  value       = data.aws_iam_policy_document.app.json
}
