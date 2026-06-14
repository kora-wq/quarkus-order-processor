# Backend config for the staging environment.
# Usage: terraform init -backend-config=env/staging.backend.hcl

bucket         = "stock-order-processor-tfstate-111122223333"
key            = "stock-order-processor/staging/terraform.tfstate"
region         = "us-east-1"
dynamodb_table = "stock-order-processor-tflock"
encrypt        = true

# Terraform >= 1.10 alternative to DynamoDB locking:
# use_lockfile = true
