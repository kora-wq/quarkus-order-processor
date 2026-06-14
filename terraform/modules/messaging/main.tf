# ---------------------------------------------------------------------------
# Messaging
#
# Topology:
#   SNS order-created  --> SQS order-events  (+ DLQ)   <- app consumes this
#   SNS order-results  --> SQS order-results (+ DLQ)
#
# All topics and queues are KMS-encrypted. Each main queue has a dedicated DLQ
# with a redrive policy. SNS->SQS delivery is authorised by a queue policy that
# only trusts the specific topic ARN.
# ---------------------------------------------------------------------------

locals {
  pairs = {
    created = {
      topic_name = var.created_topic_name
      queue_name = var.events_queue_name
    }
    results = {
      topic_name = var.results_topic_name
      queue_name = var.results_queue_name
    }
  }
}

# ── SNS topics ────────────────────────────────────────────────────────────────
resource "aws_sns_topic" "this" {
  for_each = local.pairs

  name              = "${var.name}-${each.value.topic_name}"
  kms_master_key_id = var.kms_key_id

  tags = merge(var.tags, { Name = "${var.name}-${each.value.topic_name}" })
}

# ── Dead-letter queues ────────────────────────────────────────────────────────
resource "aws_sqs_queue" "dlq" {
  for_each = local.pairs

  name                              = "${var.name}-${each.value.queue_name}-dlq"
  kms_master_key_id                 = var.kms_key_id
  kms_data_key_reuse_period_seconds = 300
  message_retention_seconds         = 1209600 # 14 days — keep failures for investigation

  tags = merge(var.tags, { Name = "${var.name}-${each.value.queue_name}-dlq" })
}

# ── Main queues ───────────────────────────────────────────────────────────────
resource "aws_sqs_queue" "main" {
  for_each = local.pairs

  name                              = "${var.name}-${each.value.queue_name}"
  kms_master_key_id                 = var.kms_key_id
  kms_data_key_reuse_period_seconds = 300
  visibility_timeout_seconds        = var.visibility_timeout_seconds
  message_retention_seconds         = var.message_retention_seconds

  redrive_policy = jsonencode({
    deadLetterTargetArn = aws_sqs_queue.dlq[each.key].arn
    maxReceiveCount     = var.max_receive_count
  })

  tags = merge(var.tags, { Name = "${var.name}-${each.value.queue_name}" })
}

# Allow the DLQ to be a redrive target only from its source queue.
resource "aws_sqs_queue_redrive_allow_policy" "dlq" {
  for_each = local.pairs

  queue_url = aws_sqs_queue.dlq[each.key].id
  redrive_allow_policy = jsonencode({
    redrivePermission = "byQueue"
    sourceQueueArns   = [aws_sqs_queue.main[each.key].arn]
  })
}

# ── Queue policy: permit the paired SNS topic to deliver messages ─────────────
data "aws_iam_policy_document" "queue" {
  for_each = local.pairs

  statement {
    sid       = "AllowSNSDelivery"
    effect    = "Allow"
    actions   = ["sqs:SendMessage"]
    resources = [aws_sqs_queue.main[each.key].arn]

    principals {
      type        = "Service"
      identifiers = ["sns.amazonaws.com"]
    }

    condition {
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = [aws_sns_topic.this[each.key].arn]
    }
  }
}

resource "aws_sqs_queue_policy" "main" {
  for_each = local.pairs

  queue_url = aws_sqs_queue.main[each.key].id
  policy    = data.aws_iam_policy_document.queue[each.key].json
}

# ── Subscriptions ─────────────────────────────────────────────────────────────
resource "aws_sns_topic_subscription" "this" {
  for_each = local.pairs

  topic_arn            = aws_sns_topic.this[each.key].arn
  protocol             = "sqs"
  endpoint             = aws_sqs_queue.main[each.key].arn
  raw_message_delivery = var.raw_message_delivery
}

# ---------------------------------------------------------------------------
# Least-privilege IAM policy for the application:
#   - publish to both topics
#   - consume + delete + manage visibility on both main queues
#   - use the KMS key for SSE
# Emitted as JSON for the app's IRSA role.
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "app" {
  statement {
    sid       = "PublishToTopics"
    effect    = "Allow"
    actions   = ["sns:Publish", "sns:GetTopicAttributes"]
    resources = [for t in aws_sns_topic.this : t.arn]
  }

  statement {
    sid    = "ConsumeQueues"
    effect = "Allow"
    actions = [
      "sqs:ReceiveMessage",
      "sqs:DeleteMessage",
      "sqs:GetQueueAttributes",
      "sqs:GetQueueUrl",
      "sqs:ChangeMessageVisibility",
    ]
    resources = concat(
      [for q in aws_sqs_queue.main : q.arn],
      [for q in aws_sqs_queue.dlq : q.arn],
    )
  }

  statement {
    sid    = "UseMessagingKmsKey"
    effect = "Allow"
    actions = [
      "kms:Decrypt",
      "kms:GenerateDataKey",
    ]
    resources = [var.kms_key_arn]
  }
}
