# ---------------------------------------------------------------------------
# Observability
#
# - KMS-encrypted CloudWatch log group for the application
# - An IAM policy (emitted as JSON) granting the app least-privilege access to
#   write logs and X-Ray traces; attached to the app IRSA role by the root module
# - Optional Container Insights via the amazon-cloudwatch-observability add-on,
#   backed by its own IRSA role
#
# Note on metrics: the app already exposes Prometheus metrics at /q/metrics.
# To scrape them, install kube-prometheus-stack via Helm (left out here to keep
# the platform footprint minimal; add a helm_release if you run Prometheus).
# ---------------------------------------------------------------------------

resource "aws_cloudwatch_log_group" "app" {
  name              = "/eks/${var.cluster_name}/${var.app_namespace}/app"
  retention_in_days = var.log_retention_days
  kms_key_id        = var.kms_key_arn
  tags              = var.tags
}

# Policy the application uses to ship logs and traces.
data "aws_iam_policy_document" "app" {
  statement {
    sid    = "WriteAppLogs"
    effect = "Allow"
    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:DescribeLogStreams",
    ]
    resources = ["${aws_cloudwatch_log_group.app.arn}:*"]
  }

  statement {
    sid    = "WriteXRayTraces"
    effect = "Allow"
    actions = [
      "xray:PutTraceSegments",
      "xray:PutTelemetryRecords",
      "xray:GetSamplingRules",
      "xray:GetSamplingTargets",
      "xray:GetSamplingStatisticSummaries",
    ]
    resources = ["*"] # X-Ray actions do not support resource-level scoping
  }
}

# ---------------------------------------------------------------------------
# Container Insights (optional)
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "cw_agent_assume" {
  count = var.enable_container_insights ? 1 : 0

  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [var.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${var.oidc_provider}:sub"
      values   = ["system:serviceaccount:amazon-cloudwatch:cloudwatch-agent"]
    }

    condition {
      test     = "StringEquals"
      variable = "${var.oidc_provider}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "cw_agent" {
  count              = var.enable_container_insights ? 1 : 0
  name               = "${var.name}-cw-agent"
  assume_role_policy = data.aws_iam_policy_document.cw_agent_assume[0].json
  tags               = var.tags
}

resource "aws_iam_role_policy_attachment" "cw_agent" {
  count      = var.enable_container_insights ? 1 : 0
  role       = aws_iam_role.cw_agent[0].name
  policy_arn = "arn:aws:iam::aws:policy/CloudWatchAgentServerPolicy"
}

resource "aws_eks_addon" "cloudwatch_observability" {
  count                       = var.enable_container_insights ? 1 : 0
  cluster_name                = var.cluster_name
  addon_name                  = "amazon-cloudwatch-observability"
  service_account_role_arn    = aws_iam_role.cw_agent[0].arn
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
  tags                        = var.tags
}
