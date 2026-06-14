terraform {
  required_version = ">= 1.9.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.60"
    }
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.31"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.14"
    }
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
  }

  # ---------------------------------------------------------------------------
  # Remote state — S3 backend with state locking.
  #
  # This block is intentionally PARTIAL. Concrete values are supplied per
  # environment at init time so a single root module can serve dev/staging/prod:
  #
  #   terraform init -backend-config=env/dev.backend.hcl
  #
  # See env/<env>.backend.hcl for the bucket/key/region/lock settings.
  #
  # Note on locking:
  #   - Terraform >= 1.10 supports native S3 lockfiles (use_lockfile = true),
  #     removing the need for a DynamoDB table.
  #   - For broad compatibility (TF 1.9) we default to a DynamoDB lock table,
  #     configured via the backend hcl files.
  # ---------------------------------------------------------------------------
  backend "s3" {}
}
