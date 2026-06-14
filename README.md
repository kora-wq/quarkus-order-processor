# Quarkus Order Processor

An event-driven stock-order processing service built with Quarkus 3.15, Java 21 Virtual Threads, and AWS SNS/SQS.

```
POST /api/orders
    ──► OrderService (validate + create)
    ──► SnsOrderPublisher (SNS publish with retry)
    ──► SNS topic  ──fan-out──► SQS queue
    ──► OrderEventConsumer (virtual-thread poller)
    ──► OrderMessageHandler (deserialise + process)
    ──► 202 Accepted {orderId, status, timestamp}
```

---

## Table of Contents

- [Prerequisites](#prerequisites)
- [Run Locally](#run-locally)
  - [Option A — Quarkus Dev Mode (recommended for development)](#option-a--quarkus-dev-mode-recommended-for-development)
  - [Option B — Docker Compose (production-like)](#option-b--docker-compose-production-like)
- [API Reference](#api-reference)
- [Run Tests](#run-tests)
  - [Unit Tests](#unit-tests)
  - [End-to-End Integration Tests](#end-to-end-integration-tests)
- [Observability](#observability)
- [Deploy to EKS](#deploy-to-eks)
  - [Prerequisites](#eks-prerequisites)
  - [1. Build and push the container image](#1-build-and-push-the-container-image)
  - [2. Kubernetes manifests](#2-kubernetes-manifests)
  - [3. Deploy](#3-deploy)
  - [4. Verify](#4-verify)
- [Project Structure](#project-structure)
- [Configuration Reference](#configuration-reference)

---

## Prerequisites

| Tool | Minimum version | Notes |
|------|----------------|-------|
| Java | 21 | `JAVA_HOME` must point to JDK 21 |
| Maven | 3.9 | Use the included `./mvnw` wrapper |
| Docker | 24+ | Required for Docker Compose and E2E tests |
| AWS CLI v2 | any | Optional — only for manual LocalStack inspection |

Set `JAVA_HOME` before running any Maven commands:

```bash
# macOS (Homebrew)
export JAVA_HOME="$(brew --prefix openjdk@21)/libexec/openjdk.jdk/Contents/Home"
export PATH="$JAVA_HOME/bin:$PATH"
```

---

## Run Locally

### Option A — Quarkus Dev Mode (recommended for development)

Dev Mode automatically starts a LocalStack container (via Quarkus Dev Services), creates the SNS topic and SQS queue, and enables live-reload.

```bash
./mvnw quarkus:dev
```

The app is available at <http://localhost:8080>.  
The Quarkus Dev UI is at <http://localhost:8080/q/dev/>.

### Option B — Docker Compose (production-like)

This option runs the fully packaged JVM image alongside LocalStack.

**Step 1 — Package the application:**

```bash
./mvnw package -DskipTests
```

**Step 2 — Build the container image:**

```bash
docker build -f src/main/docker/Dockerfile.jvm \
             -t quarkus/quarkus-order-processor-jvm .
```

**Step 3 — Start the stack:**

```bash
docker compose up
```

Services started:

| Service | Port | Description |
|---------|------|-------------|
| `order-processor` | 8080 | Quarkus REST API |
| `localstack` | 4566 | SNS + SQS |

The Quarkus app is healthy when `/q/health/live` returns `UP`.

**Stop and clean up:**

```bash
docker compose down
```

**Optional Prometheus scraping:**

```bash
docker compose --profile observability up
# Prometheus UI: http://localhost:9090
```

#### Manual LocalStack inspection

```bash
# List SNS topics
aws --endpoint-url=http://localhost:4566 sns list-topics

# List SQS queues
aws --endpoint-url=http://localhost:4566 sqs list-queues

# Peek at the SQS queue
aws --endpoint-url=http://localhost:4566 sqs receive-message \
    --queue-url http://localhost:4566/000000000000/order-events
```

---

## API Reference

### `POST /api/orders`

Submit a new stock order for processing.

**Request body:**

```json
{
  "userId":   "user-42",
  "symbol":   "AAPL",
  "quantity": 100,
  "price":    182.50,
  "side":     "BUY"
}
```

| Field | Type | Constraints |
|-------|------|-------------|
| `userId` | string | required, non-blank |
| `symbol` | string | required, 1–10 characters |
| `quantity` | integer | must be > 0 |
| `price` | number | must be > 0 |
| `side` | `BUY` or `SELL` | required |

**202 Accepted** — Order accepted and event dispatched:

```json
{
  "orderId":   "c9b6f1a2-4e3d-4b8a-9c7f-1234abcd5678",
  "status":    "PENDING",
  "timestamp": "2026-05-31T14:00:00.000Z"
}
```

**400 Bad Request** — Validation failure (Bean Validation or business rule):

```json
{
  "error":     "quantity: quantity must be greater than 0",
  "timestamp": "2026-05-31T14:00:00.123Z"
}
```

**503 Service Unavailable** — Order created but SNS publish failed after retries:

```json
{
  "error":     "Order accepted but event dispatch failed; please retry",
  "timestamp": "2026-05-31T14:00:00.456Z"
}
```

### Operational endpoints

| Endpoint | Description |
|----------|-------------|
| `GET /q/health` | Full health (liveness + readiness) |
| `GET /q/health/live` | Liveness probe |
| `GET /q/health/ready` | Readiness probe |
| `GET /q/metrics` | Prometheus metrics |
| `GET /q/dev/` | Dev UI (dev mode only) |

---

## Run Tests

### Unit Tests

No Docker required. AWS clients are replaced with Mockito mocks.

```bash
./mvnw test
```

This runs:

- `HealthTest` — liveness and readiness checks
- `OrderResourceTest` — REST endpoint: happy path, Bean Validation, business rules

### End-to-End Integration Tests

Requires Docker. Testcontainers starts a real LocalStack container, the app runs as the packaged JAR, and REST Assured exercises the full SNS → SQS → consumer pipeline.

```bash
# Package first, then run ITs
./mvnw verify -Pe2e
```

What the E2E suite covers:

| Test | Assertion |
|------|-----------|
| Happy-path POST | 202 + orderId + PENDING |
| SNS fan-out | Message appears in SQS |
| Consumer processing | Queue drains within 30 s |
| Concurrent orders (3) | All return 202 |
| Null `side` | 400 via `@NotNull` Bean Validation |
| Blank `userId` | 400 with field name in error |
| Zero quantity | 400 with field name in error |
| Negative price | 400 with field name in error |
| Symbol too long | 400 with field name in error |
| Balance exceeded | 400 (business rule) |
| `/q/health` | 200 UP |
| `/q/health/live` | 200 UP |
| `/q/health/ready` | 200 UP |
| `/q/metrics` | Prometheus output exposed |

---

## Observability

| Signal | Endpoint / config |
|--------|------------------|
| Metrics | `GET /q/metrics` (Prometheus) |
| Traces | OTLP gRPC — configure `quarkus.otel.exporter.otlp.endpoint` |
| Health | `GET /q/health` |

In Dev Mode, traces are printed to the console (`quarkus.otel.traces.exporter=logging`).

---

## Deploy to EKS

### EKS Prerequisites

- `kubectl` configured with the target cluster context
- IAM role with `sns:Publish`, `sqs:ReceiveMessage`, `sqs:DeleteMessage`, `sqs:GetQueueUrl`, `sqs:GetQueueAttributes`, `sqs:CreateQueue`, `sns:CreateTopic`, `sns:Subscribe` attached to the EKS node group or pod service account (IRSA)
- An ECR repository (or any OCI-compatible registry)

### 1. Build and push the container image

```bash
# Quarkus native (smallest image, fastest startup)
./mvnw package -Pnative -Dquarkus.container-image.push=true \
    -Dquarkus.container-image.registry=<ACCOUNT_ID>.dkr.ecr.<REGION>.amazonaws.com \
    -Dquarkus.container-image.group=kora \
    -Dquarkus.container-image.name=quarkus-order-processor

# OR build JVM image and push manually
./mvnw package -DskipTests
docker build -f src/main/docker/Dockerfile.jvm \
             -t <ACCOUNT_ID>.dkr.ecr.<REGION>.amazonaws.com/kora/quarkus-order-processor:latest .
aws ecr get-login-password | docker login --username AWS --password-stdin \
    <ACCOUNT_ID>.dkr.ecr.<REGION>.amazonaws.com
docker push <ACCOUNT_ID>.dkr.ecr.<REGION>.amazonaws.com/kora/quarkus-order-processor:latest
```

### 2. Kubernetes manifests

Create a `k8s/` directory with the following files:

**`k8s/namespace.yaml`**

```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: order-processor
```

**`k8s/configmap.yaml`**

```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: order-processor-config
  namespace: order-processor
data:
  QUARKUS_SNS_AWS_REGION: "us-east-1"
  QUARKUS_SQS_AWS_REGION: "us-east-1"
  ORDER_MESSAGING_TOPIC_NAME: "order-events"
  ORDER_MESSAGING_QUEUE_NAME: "order-events"
  ORDER_MESSAGING_CONSUMER_ENABLED: "true"
  QUARKUS_SNS_DEVSERVICES_ENABLED: "false"
  QUARKUS_SQS_DEVSERVICES_ENABLED: "false"
  QUARKUS_OTEL_EXPORTER_OTLP_ENDPOINT: "http://otel-collector:4317"
```

**`k8s/deployment.yaml`**

```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: order-processor
  namespace: order-processor
  labels:
    app: order-processor
spec:
  replicas: 2
  selector:
    matchLabels:
      app: order-processor
  template:
    metadata:
      labels:
        app: order-processor
      annotations:
        prometheus.io/scrape: "true"
        prometheus.io/path:   "/q/metrics"
        prometheus.io/port:   "8080"
    spec:
      serviceAccountName: order-processor   # must have IRSA for SNS/SQS
      containers:
        - name: order-processor
          image: <ACCOUNT_ID>.dkr.ecr.<REGION>.amazonaws.com/kora/quarkus-order-processor:latest
          ports:
            - containerPort: 8080
          envFrom:
            - configMapRef:
                name: order-processor-config
          resources:
            requests:
              cpu:    "250m"
              memory: "256Mi"
            limits:
              cpu:    "1000m"
              memory: "512Mi"
          livenessProbe:
            httpGet:
              path: /q/health/live
              port: 8080
            initialDelaySeconds: 15
            periodSeconds: 10
            failureThreshold: 3
          readinessProbe:
            httpGet:
              path: /q/health/ready
              port: 8080
            initialDelaySeconds: 10
            periodSeconds: 5
            failureThreshold: 3
          startupProbe:
            httpGet:
              path: /q/health/live
              port: 8080
            failureThreshold: 12
            periodSeconds: 5
```

**`k8s/service.yaml`**

```yaml
apiVersion: v1
kind: Service
metadata:
  name: order-processor
  namespace: order-processor
spec:
  selector:
    app: order-processor
  ports:
    - port: 80
      targetPort: 8080
  type: ClusterIP
```

**`k8s/hpa.yaml`** (optional horizontal pod autoscaler)

```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: order-processor
  namespace: order-processor
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: order-processor
  minReplicas: 2
  maxReplicas: 10
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 70
```

### 3. Deploy

```bash
kubectl apply -f k8s/namespace.yaml
kubectl apply -f k8s/configmap.yaml
kubectl apply -f k8s/deployment.yaml
kubectl apply -f k8s/service.yaml
kubectl apply -f k8s/hpa.yaml   # optional
```

### 4. Verify

```bash
# Watch pod rollout
kubectl rollout status deployment/order-processor -n order-processor

# Check health from inside the cluster
kubectl run -n order-processor --rm -it curler --image=curlimages/curl --restart=Never \
    -- curl -s http://order-processor/q/health | jq .

# Expose locally for a quick smoke-test
kubectl port-forward svc/order-processor 8080:80 -n order-processor &
curl -s -X POST http://localhost:8080/api/orders \
     -H 'Content-Type: application/json' \
     -d '{"userId":"k8s-test","symbol":"AAPL","quantity":1,"price":180.00,"side":"BUY"}'
```

---

## Project Structure

```
quarkus-order-processor/
├── src/
│   ├── main/
│   │   ├── java/com/kora/orderprocessor/
│   │   │   ├── messaging/
│   │   │   │   ├── AwsMessagingSetup.java       # SNS topic + SQS queue provisioning
│   │   │   │   ├── OrderEventConsumer.java       # Virtual-thread SQS poller
│   │   │   │   ├── OrderMessageHandler.java      # Message deserialisation + processing
│   │   │   │   ├── SnsMessageEnvelope.java       # SNS → SQS envelope unwrapper
│   │   │   │   ├── SnsOrderPublisher.java        # SNS publisher with @Retry + @Timeout
│   │   │   │   └── SnsPublishException.java
│   │   │   ├── model/
│   │   │   │   ├── CreateOrderRequest.java       # REST request DTO (Bean Validation)
│   │   │   │   ├── ErrorResponse.java            # Typed error response
│   │   │   │   ├── Order.java                    # Domain record
│   │   │   │   ├── OrderAcceptedResponse.java    # 202 response DTO
│   │   │   │   ├── OrderSide.java                # BUY / SELL
│   │   │   │   ├── OrderStatus.java              # PENDING / EXECUTED / REJECTED
│   │   │   │   └── event/
│   │   │   │       ├── OrderCreatedEvent.java
│   │   │   │       ├── OrderExecutedEvent.java
│   │   │   │       └── OrderRejectedEvent.java
│   │   │   ├── resource/
│   │   │   │   ├── ConstraintViolationExceptionMapper.java
│   │   │   │   └── OrderResource.java            # POST /api/orders
│   │   │   └── service/
│   │   │       ├── OrderService.java             # Business logic
│   │   │       └── OrderValidationException.java
│   │   ├── docker/
│   │   │   ├── Dockerfile.jvm
│   │   │   └── Dockerfile.native
│   │   └── resources/
│   │       ├── application.properties
│   │       ├── application-dev.properties
│   │       └── application-localstack.properties
│   └── test/
│       └── java/com/kora/orderprocessor/
│           ├── e2e/
│           │   ├── LocalStackTestResource.java   # Testcontainers resource manager
│           │   └── OrderProcessorIT.java         # End-to-end integration tests
│           ├── HealthTest.java
│           ├── MockAwsClientsProducer.java
│           ├── MockAwsTestProfile.java
│           └── OrderResourceTest.java
├── localstack/init/
│   └── 01-create-resources.sh                   # Optional manual init script
├── docker-compose.yml
├── prometheus.yml
└── pom.xml
```

---

## Configuration Reference

All properties can be overridden with environment variables (replace `.` with `_` and uppercase). Key properties:

| Property | Default | Description |
|----------|---------|-------------|
| `order.messaging.topic-name` | `order-events` | SNS topic name |
| `order.messaging.queue-name` | `order-events` | SQS queue name |
| `order.messaging.consumer-enabled` | `true` | Enable SQS polling consumer |
| `order.service.max-notional-value` | `1000000.0` | Per-order notional cap (USD) |
| `order.service.mock-balance-per-user` | `500000.0` | Mock account balance per user (USD) |
| `quarkus.sns.endpoint-override` | _(AWS default)_ | Override SNS endpoint (LocalStack) |
| `quarkus.sqs.endpoint-override` | _(AWS default)_ | Override SQS endpoint (LocalStack) |
| `quarkus.otel.exporter.otlp.endpoint` | _(disabled)_ | OTLP collector endpoint |
