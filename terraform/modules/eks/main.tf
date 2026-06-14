# ---------------------------------------------------------------------------
# EKS
#
# Wraps terraform-aws-modules/eks. Provides:
#   - OIDC provider for IRSA
#   - control-plane logging to CloudWatch
#   - secrets envelope encryption with a caller-supplied KMS key
#   - a managed node group in private subnets
#   - core managed add-ons (vpc-cni w/ IRSA, coredns, kube-proxy, pod identity)
#   - API-based access entries for admin roles
# ---------------------------------------------------------------------------

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.24"

  cluster_name    = var.name
  cluster_version = var.cluster_version

  vpc_id     = var.vpc_id
  subnet_ids = var.subnet_ids

  cluster_endpoint_public_access       = var.endpoint_public_access
  cluster_endpoint_public_access_cidrs = var.endpoint_public_access_cidrs
  cluster_endpoint_private_access      = true

  # All control-plane log types shipped to CloudWatch.
  cluster_enabled_log_types              = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
  cloudwatch_log_group_retention_in_days = var.log_retention_days

  # Envelope-encrypt Kubernetes secrets with our CMK (module does not create one).
  create_kms_key = false
  cluster_encryption_config = {
    provider_key_arn = var.secrets_kms_key_arn
    resources        = ["secrets"]
  }

  # IRSA: create the OIDC provider.
  enable_irsa = true

  # Core add-ons. vpc-cni gets its own IRSA role for least privilege.
  cluster_addons = {
    coredns = {
      most_recent = true
    }
    kube-proxy = {
      most_recent = true
    }
    eks-pod-identity-agent = {
      most_recent = true
    }
    vpc-cni = {
      most_recent              = true
      before_compute           = true
      service_account_role_arn = aws_iam_role.vpc_cni.arn
    }
  }

  eks_managed_node_group_defaults = {
    ami_type = "AL2023_x86_64_STANDARD"
  }

  eks_managed_node_groups = {
    default = {
      instance_types = var.instance_types
      capacity_type  = var.capacity_type

      min_size     = var.min_size
      max_size     = var.max_size
      desired_size = var.desired_size

      # Harden the node IMDS: hop limit 1 blocks pods from stealing node creds.
      metadata_options = {
        http_endpoint               = "enabled"
        http_tokens                 = "required"
        http_put_response_hop_limit = 1
      }

      labels = {
        workload = "general"
      }

      tags = var.tags
    }
  }

  # Access entries: cluster creator + supplied admin roles get cluster-admin.
  enable_cluster_creator_admin_permissions = true
  authentication_mode                      = "API"

  access_entries = {
    for idx, role_arn in var.admin_role_arns : "admin-${idx}" => {
      principal_arn = role_arn
      policy_associations = {
        admin = {
          policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = {
            type = "cluster"
          }
        }
      }
    }
  }

  tags = var.tags
}

# ---------------------------------------------------------------------------
# IRSA role for the VPC CNI add-on (least privilege networking).
# ---------------------------------------------------------------------------
data "aws_iam_policy_document" "vpc_cni_assume" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [module.eks.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${module.eks.oidc_provider}:sub"
      values   = ["system:serviceaccount:kube-system:aws-node"]
    }

    condition {
      test     = "StringEquals"
      variable = "${module.eks.oidc_provider}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "vpc_cni" {
  name               = "${var.name}-vpc-cni"
  assume_role_policy = data.aws_iam_policy_document.vpc_cni_assume.json
  tags               = var.tags
}

resource "aws_iam_role_policy_attachment" "vpc_cni" {
  role       = aws_iam_role.vpc_cni.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
}
