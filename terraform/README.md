# Stock Order Processor — Terraform (AWS EKS)

Production-grade, module-based Terraform that provisions the full AWS platform for the Quarkus Stock Order Processor and deploys the application onto EKS.

All resources are prefixed `stock-order-processor`; the effective name is `stock-order-processor-<environment>`.

## What gets created

| Domain | Resources |
|--------|-----------|
| Networking | VPC (3 AZs), public/private subnets, NAT gateway(s), VPC flow logs, ALB security group |
| Encryption | Rotating KMS CMKs for EKS secrets, ECR, SNS/SQS, CloudWatch Logs |
| Registry | ECR repo (scan-on-push, KMS, lifecycle policy) |
| Compute | EKS cluster (OIDC/IRSA, control-plane logging, secrets encryption), managed node group, core add-ons |
| Messaging | SNS `order-created` + `order-results`, SQS `order-events` + `order-results` each with a DLQ + redrive |
| Ingress | AWS Load Balancer Controller (Helm), ALB Ingress with ACM TLS, optional WAFv2 |
| Observability | KMS-encrypted CloudWatch log group, X-Ray/CloudWatch IAM, optional Container Insights |
| Application | Namespace, IRSA service account, ConfigMap, Secret, Deployment, Service, HPA, Ingress |

## Architecture

```mermaid
flowchart LR
  client[Client] --> alb[ALB + WAF]
  alb --> app[order-processor pods]
  app -->|publish| created[SNS order-created]
  app -->|publish| results[SNS order-results]
  created --> q1[SQS order-events]
  results --> q2[SQS order-results]
  q1 --> dlq1[(DLQ)]
  q2 --> dlq2[(DLQ)]
  app -->|consume| q1
  app --> cw[CloudWatch / X-Ray]
```

## Prerequisites

- Terraform >= 1.9
- AWS CLI v2, authenticated with sufficient privileges
- `kubectl` and `helm`
- Docker (to build and push the application image)
- An ACM certificate in the target region for the ingress hostname

## Project layout

```
terraform/
  versions.tf  providers.tf  main.tf  variables.tf  outputs.tf  locals.tf
  terraform.tfvars.example
  env/
    dev.tfvars  staging.tfvars  prod.tfvars
    dev.backend.hcl  staging.backend.hcl  prod.backend.hcl
  modules/
    networking/  kms/  ecr/  eks/  irsa/
    messaging/  alb-controller/  observability/  app/
```

## One-time backend bootstrap

Remote state lives in S3 with a DynamoDB lock table. Create them once per account (they cannot live in the state they back):

```bash
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
REGION=us-east-1
BUCKET="stock-order-processor-tfstate-${ACCOUNT_ID}"

aws s3api create-bucket --bucket "$BUCKET" --region "$REGION"
aws s3api put-bucket-versioning --bucket "$BUCKET" \
  --versioning-configuration Status=Enabled
aws s3api put-bucket-encryption --bucket "$BUCKET" \
  --server-side-encryption-configuration \
  '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"aws:kms"}}]}'

aws dynamodb create-table \
  --table-name stock-order-processor-tflock \
  --attribute-definitions AttributeName=LockID,AttributeType=S \
  --key-schema AttributeName=LockID,KeyType=HASH \
  --billing-mode PAY_PER_REQUEST \
  --region "$REGION"
```

Then update the `bucket` / `dynamodb_table` values in `env/*.backend.hcl` to match.

> Terraform >= 1.10 supports native S3 lockfiles (`use_lockfile = true`), which removes the DynamoDB dependency. The backend files include a commented example.

## Deploy an environment

The same root module serves every environment; select one with the matching backend + tfvars.

```bash
cd terraform

# 1. Initialise the backend for the environment
terraform init -backend-config=env/dev.backend.hcl

# 2. Review the plan
terraform plan -var-file=env/dev.tfvars

# 3. Apply
terraform apply -var-file=env/dev.tfvars
```

> Switching environments re-initialises the backend:
> `terraform init -reconfigure -backend-config=env/prod.backend.hcl`

## Build and push the application image

The ECR repository is created by Terraform. After the first `apply`:

```bash
cd ..  # repo root (where pom.xml lives)

ECR_URL=$(terraform -chdir=terraform output -raw ecr_repository_url)
REGION=$(terraform -chdir=terraform output -raw region)
TAG=$(git rev-parse --short HEAD)

# Build the runnable JAR and the JVM image
./mvnw package -DskipTests
docker build -f src/main/docker/Dockerfile.jvm -t "${ECR_URL}:${TAG}" .

# Authenticate and push
aws ecr get-login-password --region "$REGION" \
  | docker login --username AWS --password-stdin "${ECR_URL%/*}"
docker push "${ECR_URL}:${TAG}"
```

Then roll the deployment to that tag by setting `app_image_tag` and re-applying:

```bash
terraform -chdir=terraform apply -var-file=env/dev.tfvars -var="app_image_tag=${TAG}"
```

## Configure kubectl

```bash
$(terraform -chdir=terraform output -raw configure_kubectl)
kubectl get pods -n order-processor
```

## Smoke test

```bash
# Wait for the ALB hostname to be assigned
terraform -chdir=terraform output -raw app_ingress_hostname

# Submit an order (replace host with your ingress_host / ALB DNS)
curl -sS -X POST https://orders.dev.example.com/api/orders \
  -H 'Content-Type: application/json' \
  -d '{"userId":"u-1","symbol":"AAPL","quantity":10,"price":175.50,"side":"BUY"}'

# Health
curl -s https://orders.dev.example.com/q/health | jq .
```

## How the app connects to AWS

- Credentials: the pod's service account is annotated with an IRSA role
  (`app_role_arn`). The AWS SDK default credential provider chain picks up the
  projected token automatically — no static keys.
- Topic/queue wiring: the ConfigMap sets `ORDER_MESSAGING_TOPIC_NAME` and
  `ORDER_MESSAGING_QUEUE_NAME` to the Terraform-created resources. The app's
  `AwsMessagingSetup` performs idempotent get-or-create on these names, so it
  binds to the existing infrastructure rather than creating its own.

## Tagging

Every resource carries `Project`, `Environment`, `ManagedBy=Terraform`, `Owner`,
and `CostCenter` via the AWS provider `default_tags`. Add more via
`additional_tags`.

## Destroy

```bash
# Application + platform for an environment
terraform -chdir=terraform destroy -var-file=env/dev.tfvars
```

Order matters if you destroy partially: the ALB Ingress (and its ALB) must be
removed before the cluster/VPC. `terraform destroy` handles this automatically
via dependencies. The S3 state bucket and DynamoDB lock table are not managed by
this configuration and must be deleted manually if you are fully decommissioning.

## Security notes

- Least-privilege IRSA for the app (scoped to the exact topic/queue/KMS ARNs).
- KMS encryption for EKS secrets, ECR images, SNS/SQS payloads, and logs; key
  rotation enabled.
- Hardened pods: non-root, read-only root filesystem, dropped capabilities,
  `RuntimeDefault` seccomp, IMDS hop limit 1 on nodes.
- Optional WAFv2 (AWS managed rule sets + per-IP rate limiting) on the ALB.
- Tighten `cluster_endpoint_public_access_cidrs` for staging/prod.
