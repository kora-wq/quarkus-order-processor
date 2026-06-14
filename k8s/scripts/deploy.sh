#!/usr/bin/env bash
# deploy.sh — Build, push, and deploy the Order Processor to EKS.
#
# Usage:
#   ./k8s/scripts/deploy.sh <environment> <aws-account-id> <aws-region> [git-sha]
#
#   environment    : staging | prod
#   aws-account-id : 12-digit AWS account number
#   aws-region     : e.g. us-east-1
#   git-sha        : optional; defaults to the current HEAD short SHA
#
# Examples:
#   ./k8s/scripts/deploy.sh staging 123456789012 us-east-1
#   ./k8s/scripts/deploy.sh prod    123456789012 us-east-1 a1b2c3d
set -euo pipefail

ENVIRONMENT="${1:?Usage: $0 <staging|prod> <account-id> <region> [git-sha]}"
ACCOUNT_ID="${2:?Missing AWS account ID}"
REGION="${3:?Missing AWS region}"
GIT_SHA="${4:-$(git rev-parse --short HEAD)}"

ECR_REGISTRY="${ACCOUNT_ID}.dkr.ecr.${REGION}.amazonaws.com"
IMAGE_REPO="${ECR_REGISTRY}/kora/quarkus-order-processor"
IMAGE_TAG="${ENVIRONMENT}-${GIT_SHA}"
OVERLAY="k8s/overlays/${ENVIRONMENT}"

echo "==> Building application JAR..."
./mvnw package -DskipTests -B -q

echo "==> Building container image: ${IMAGE_REPO}:${IMAGE_TAG}"
docker build \
  -f src/main/docker/Dockerfile.jvm \
  -t "${IMAGE_REPO}:${IMAGE_TAG}" \
  .

echo "==> Authenticating with ECR..."
aws ecr get-login-password --region "${REGION}" \
  | docker login --username AWS --password-stdin "${ECR_REGISTRY}"

echo "==> Pushing image..."
docker push "${IMAGE_REPO}:${IMAGE_TAG}"

echo "==> Updating kustomization image tag (${ENVIRONMENT})..."
pushd "${OVERLAY}" > /dev/null
kustomize edit set image \
  "quarkus/quarkus-order-processor-jvm=${IMAGE_REPO}:${IMAGE_TAG}"
popd > /dev/null

echo "==> Dry-run (what will be applied)..."
kubectl kustomize "${OVERLAY}"

echo ""
read -rp "Apply to cluster? [y/N] " confirm
if [[ "${confirm}" != "y" && "${confirm}" != "Y" ]]; then
  echo "Aborted."
  exit 0
fi

echo "==> Applying manifests..."
kubectl apply -k "${OVERLAY}" --server-side

echo "==> Waiting for rollout..."
kubectl rollout status deployment/order-processor \
  -n "order-processor" \
  --timeout=120s

echo "==> Verifying health..."
kubectl run smoke-test-${GIT_SHA} \
  --namespace=order-processor \
  --rm --attach --restart=Never \
  --image=curlimages/curl:8.8.0 \
  -- curl -sf http://order-processor/q/health | grep -q '"status":"UP"'

echo ""
echo "Deployment complete: ${IMAGE_REPO}:${IMAGE_TAG}"
