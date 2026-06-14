# ---------------------------------------------------------------------------
# AWS Load Balancer Controller
#
# Installs the controller via Helm into kube-system, backed by an IRSA role that
# carries the official AWS Load Balancer Controller IAM policy. The controller
# reconciles Kubernetes Ingress objects into AWS ALBs.
# ---------------------------------------------------------------------------

locals {
  service_account = "aws-load-balancer-controller"
  namespace       = "kube-system"
}

resource "aws_iam_policy" "controller" {
  name        = "${var.name}-alb-controller"
  description = "AWS Load Balancer Controller policy for ${var.cluster_name}"
  policy      = file("${path.module}/iam_policy.json")
  tags        = var.tags
}

data "aws_iam_policy_document" "assume" {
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
      values   = ["system:serviceaccount:${local.namespace}:${local.service_account}"]
    }

    condition {
      test     = "StringEquals"
      variable = "${var.oidc_provider}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "controller" {
  name               = "${var.name}-alb-controller"
  assume_role_policy = data.aws_iam_policy_document.assume.json
  tags               = var.tags
}

resource "aws_iam_role_policy_attachment" "controller" {
  role       = aws_iam_role.controller.name
  policy_arn = aws_iam_policy.controller.arn
}

resource "helm_release" "controller" {
  name       = "aws-load-balancer-controller"
  repository = "https://aws.github.io/eks-charts"
  chart      = "aws-load-balancer-controller"
  version    = var.chart_version
  namespace  = local.namespace

  # Wait for rollout so dependent Ingress objects can be reconciled.
  wait    = true
  timeout = 600

  set {
    name  = "clusterName"
    value = var.cluster_name
  }

  set {
    name  = "region"
    value = var.region
  }

  set {
    name  = "vpcId"
    value = var.vpc_id
  }

  # Use the pre-created IRSA service account (do not let the chart create one).
  set {
    name  = "serviceAccount.create"
    value = "true"
  }

  set {
    name  = "serviceAccount.name"
    value = local.service_account
  }

  set {
    name  = "serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn"
    value = aws_iam_role.controller.arn
  }

  depends_on = [aws_iam_role_policy_attachment.controller]
}
