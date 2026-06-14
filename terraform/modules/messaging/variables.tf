variable "name" {
  description = "Name prefix for messaging resources."
  type        = string
}

variable "kms_key_arn" {
  description = "KMS key ARN for SNS/SQS server-side encryption."
  type        = string
}

variable "kms_key_id" {
  description = "KMS key ID for SNS/SQS server-side encryption."
  type        = string
}

variable "created_topic_name" {
  description = "Name of the SNS topic for OrderCreated events."
  type        = string
  default     = "order-created"
}

variable "results_topic_name" {
  description = "Name of the SNS topic for OrderExecuted/OrderRejected events."
  type        = string
  default     = "order-results"
}

variable "events_queue_name" {
  description = "Name of the SQS queue subscribed to the OrderCreated topic (consumed by the app)."
  type        = string
  default     = "order-events"
}

variable "results_queue_name" {
  description = "Name of the SQS queue subscribed to the OrderResults topic."
  type        = string
  default     = "order-results"
}

variable "max_receive_count" {
  description = "Max receives before a message is moved to its DLQ."
  type        = number
  default     = 5
}

variable "visibility_timeout_seconds" {
  description = "SQS visibility timeout (should exceed app processing time)."
  type        = number
  default     = 60
}

variable "message_retention_seconds" {
  description = "Message retention for the main queues."
  type        = number
  default     = 345600
}

variable "raw_message_delivery" {
  description = "Enable SNS raw message delivery to SQS."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags applied to all resources."
  type        = map(string)
  default     = {}
}
