# Backend config for the prod environment.
# Usage: terraform init -backend-config=env/prod.backend.hcl

bucket         = "stock-order-processor-tfstate-111122223333"
key            = "stock-order-processor/prod/terraform.tfstate"
region         = "us-east-1"
dynamodb_table = "stock-order-processor-tflock"
encrypt        = true

# Terraform >= 1.10 alternative to DynamoDB locking:
# use_lockfile = true
