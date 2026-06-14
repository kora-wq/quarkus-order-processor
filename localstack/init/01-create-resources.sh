#!/bin/bash
set -euo pipefail

echo "Creating SNS topic and SQS queue in LocalStack..."

TOPIC_ARN=$(awslocal sns create-topic --name order-events --query TopicArn --output text)
QUEUE_URL=$(awslocal sqs create-queue --queue-name order-events --query QueueUrl --output text)
QUEUE_ARN=$(awslocal sqs get-queue-attributes \
  --queue-url "$QUEUE_URL" \
  --attribute-names QueueArn \
  --query 'Attributes.QueueArn' \
  --output text)

awslocal sns subscribe \
  --topic-arn "$TOPIC_ARN" \
  --protocol sqs \
  --notification-endpoint "$QUEUE_ARN"

echo "SNS topic: $TOPIC_ARN"
echo "SQS queue: $QUEUE_URL"
