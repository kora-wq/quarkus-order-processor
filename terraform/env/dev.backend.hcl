# Backend config for the dev environment.
# Usage: terraform init -backend-config=env/dev.backend.hcl
#
# The bucket and DynamoDB table must exist before init (see README "Bootstrap").

bucket         = "stock-order-processor-tfstate-111122223333"
key            = "stock-order-processor/dev/terraform.tfstate"
region         = "us-east-1"
dynamodb_table = "stock-order-processor-tflock"
encrypt        = true

# Terraform >= 1.10 alternative to DynamoDB locking:
# use_lockfile = true
