package com.kora.orderprocessor;

import jakarta.enterprise.context.ApplicationScoped;
import jakarta.enterprise.inject.Produces;
import software.amazon.awssdk.services.sns.SnsClient;
import software.amazon.awssdk.services.sns.model.CreateTopicRequest;
import software.amazon.awssdk.services.sns.model.CreateTopicResponse;
import software.amazon.awssdk.services.sns.model.PublishRequest;
import software.amazon.awssdk.services.sns.model.PublishResponse;
import software.amazon.awssdk.services.sns.model.SubscribeRequest;
import software.amazon.awssdk.services.sns.model.SubscribeResponse;
import software.amazon.awssdk.services.sqs.SqsClient;
import software.amazon.awssdk.services.sqs.model.CreateQueueRequest;
import software.amazon.awssdk.services.sqs.model.CreateQueueResponse;
import software.amazon.awssdk.services.sqs.model.GetQueueAttributesRequest;
import software.amazon.awssdk.services.sqs.model.GetQueueAttributesResponse;
import software.amazon.awssdk.services.sqs.model.GetQueueUrlRequest;
import software.amazon.awssdk.services.sqs.model.GetQueueUrlResponse;
import software.amazon.awssdk.services.sqs.model.QueueAttributeName;

import java.util.Map;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

@ApplicationScoped
public class MockAwsClientsProducer {

    private static final String TOPIC_ARN = "arn:aws:sns:us-east-1:000000000000:order-events";
    private static final String QUEUE_URL = "http://localhost:4566/000000000000/order-events";
    private static final String QUEUE_ARN = "arn:aws:sqs:us-east-1:000000000000:order-events";

    @Produces
    @ApplicationScoped
    SnsClient snsClient() {
        SnsClient client = mock(SnsClient.class);
        when(client.createTopic(any(CreateTopicRequest.class)))
                .thenReturn(CreateTopicResponse.builder().topicArn(TOPIC_ARN).build());
        when(client.publish(any(PublishRequest.class)))
                .thenReturn(PublishResponse.builder().messageId("test-message-id").build());
        when(client.subscribe(any(SubscribeRequest.class)))
                .thenReturn(SubscribeResponse.builder().subscriptionArn("test-subscription-arn").build());
        return client;
    }

    @Produces
    @ApplicationScoped
    SqsClient sqsClient() {
        SqsClient client = mock(SqsClient.class);
        when(client.getQueueUrl(any(GetQueueUrlRequest.class)))
                .thenReturn(GetQueueUrlResponse.builder().queueUrl(QUEUE_URL).build());
        when(client.createQueue(any(CreateQueueRequest.class)))
                .thenReturn(CreateQueueResponse.builder().queueUrl(QUEUE_URL).build());
        when(client.getQueueAttributes(any(GetQueueAttributesRequest.class)))
                .thenReturn(GetQueueAttributesResponse.builder()
                        .attributes(Map.of(QueueAttributeName.QUEUE_ARN, QUEUE_ARN))
                        .build());
        return client;
    }
}
