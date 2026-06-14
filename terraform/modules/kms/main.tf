# ---------------------------------------------------------------------------
# KMS
#
# Creates one rotating customer-managed key per logical purpose (EKS secrets,
# ECR, messaging, CloudWatch logs). Each key:
#   - has rotation enabled
#   - grants the account root full control (so IAM policies govern data-plane
#     access following AWS best practice)
#   - optionally grants specific AWS service principals (e.g. SNS delivering to
#     an encrypted SQS queue, or CloudWatch Logs encrypting a log group)
# ---------------------------------------------------------------------------

data "aws_iam_policy_document" "key" {
  for_each = var.keys

  # Root account: full control. Lets IAM policies delegate access.
  statement {
    sid       = "EnableRootAccount"
    effect    = "Allow"
    actions   = ["kms:*"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${var.account_id}:root"]
    }
  }

  # CloudWatch Logs service principal (only when allow_logs = true).
  dynamic "statement" {
    for_each = each.value.allow_logs ? [1] : []
    content {
      sid    = "AllowCloudWatchLogs"
      effect = "Allow"
      actions = [
        "kms:Encrypt*",
        "kms:Decrypt*",
        "kms:ReEncrypt*",
        "kms:GenerateDataKey*",
        "kms:Describe*",
      ]
      resources = ["*"]

      principals {
        type        = "Service"
        identifiers = ["logs.${var.region}.amazonaws.com"]
      }

      condition {
        test     = "ArnLike"
        variable = "kms:EncryptionContext:aws:logs:arn"
        values   = ["arn:aws:logs:${var.region}:${var.account_id}:log-group:*"]
      }
    }
  }

  # Extra service principals (e.g. SNS delivering to an encrypted SQS queue).
  dynamic "statement" {
    for_each = length(each.value.service_principals) > 0 ? [1] : []
    content {
      sid    = "AllowServicePrincipals"
      effect = "Allow"
      actions = [
        "kms:Decrypt",
        "kms:GenerateDataKey",
      ]
      resources = ["*"]

      principals {
        type        = "Service"
        identifiers = each.value.service_principals
      }
    }
  }
}

resource "aws_kms_key" "this" {
  for_each = var.keys

  description             = each.value.description
  deletion_window_in_days = 14
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.key[each.key].json

  tags = merge(var.tags, { Name = "${var.name}-${each.key}" })
}

resource "aws_kms_alias" "this" {
  for_each = var.keys

  name          = "alias/${var.name}-${each.key}"
  target_key_id = aws_kms_key.this[each.key].key_id
}
