package com.kora.orderprocessor.messaging;

import jakarta.enterprise.context.ApplicationScoped;
import jakarta.enterprise.event.Observes;
import org.eclipse.microprofile.config.inject.ConfigProperty;
import org.jboss.logging.Logger;
import software.amazon.awssdk.services.sns.SnsClient;
import software.amazon.awssdk.services.sns.model.CreateTopicRequest;
import software.amazon.awssdk.services.sns.model.SubscribeRequest;
import software.amazon.awssdk.services.sqs.SqsClient;
import software.amazon.awssdk.services.sqs.model.CreateQueueRequest;
import software.amazon.awssdk.services.sqs.model.GetQueueAttributesRequest;
import software.amazon.awssdk.services.sqs.model.GetQueueUrlRequest;
import software.amazon.awssdk.services.sqs.model.QueueAttributeName;
import software.amazon.awssdk.services.sqs.model.QueueDoesNotExistException;

import io.quarkus.runtime.StartupEvent;

@ApplicationScoped
public class AwsMessagingSetup {

    private static final Logger LOG = Logger.getLogger(AwsMessagingSetup.class);

    private volatile String topicArn;
    private volatile String queueUrl;

    private final SnsClient snsClient;
    private final SqsClient sqsClient;
    private final String topicName;
    private final String queueName;

    public AwsMessagingSetup(
            SnsClient snsClient,
            SqsClient sqsClient,
            @ConfigProperty(name = "order.messaging.topic-name", defaultValue = "order-events") String topicName,
            @ConfigProperty(name = "order.messaging.queue-name", defaultValue = "order-events") String queueName) {
        this.snsClient = snsClient;
        this.sqsClient = sqsClient;
        this.topicName = topicName;
        this.queueName = queueName;
    }

    void onStart(@Observes StartupEvent event) {
        topicArn = snsClient.createTopic(CreateTopicRequest.builder().name(topicName).build()).topicArn();
        LOG.infof("SNS topic ready: %s", topicArn);

        queueUrl = resolveQueueUrl();
        LOG.infof("SQS queue ready: %s", queueUrl);

        subscribeQueueToTopic();
    }

    private String resolveQueueUrl() {
        try {
            return sqsClient.getQueueUrl(GetQueueUrlRequest.builder().queueName(queueName).build()).queueUrl();
        } catch (QueueDoesNotExistException e) {
            sqsClient.createQueue(CreateQueueRequest.builder().queueName(queueName).build());
            return sqsClient.getQueueUrl(GetQueueUrlRequest.builder().queueName(queueName).build()).queueUrl();
        }
    }

    private void subscribeQueueToTopic() {
        String queueArn = sqsClient.getQueueAttributes(
                        GetQueueAttributesRequest.builder()
                                .queueUrl(queueUrl)
                                .attributeNames(QueueAttributeName.QUEUE_ARN)
                                .build())
                .attributes()
                .get(QueueAttributeName.QUEUE_ARN);

        snsClient.subscribe(
                SubscribeRequest.builder()
                        .topicArn(topicArn)
                        .protocol("sqs")
                        .endpoint(queueArn)
                        .build());

        LOG.infof("Subscribed SQS queue to SNS topic %s", topicArn);
    }

    public String getTopicArn() {
        return topicArn;
    }

    public String getQueueUrl() {
        return queueUrl;
    }
}
