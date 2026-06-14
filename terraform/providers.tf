# ---------------------------------------------------------------------------
# Providers
#
# The AWS provider applies a consistent set of default_tags to every taggable
# resource. The kubernetes and helm providers authenticate to the EKS cluster
# created in this same configuration using a short-lived token obtained via the
# aws_eks_cluster_auth data source.
# ---------------------------------------------------------------------------

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = local.common_tags
  }
}

# Token used by the kubernetes/helm providers to talk to the new cluster.
data "aws_eks_cluster_auth" "this" {
  name = module.eks.cluster_name
}

provider "kubernetes" {
  host                   = module.eks.cluster_endpoint
  cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority_data)
  token                  = data.aws_eks_cluster_auth.this.token
}

provider "helm" {
  kubernetes {
    host                   = module.eks.cluster_endpoint
    cluster_ca_certificate = base64decode(module.eks.cluster_certificate_authority_data)
    token                  = data.aws_eks_cluster_auth.this.token
  }
}
