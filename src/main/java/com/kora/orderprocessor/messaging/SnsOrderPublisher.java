package com.kora.orderprocessor.messaging;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.kora.orderprocessor.model.event.OrderCreatedEvent;
import com.kora.orderprocessor.service.OrderValidationException;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import org.eclipse.microprofile.faulttolerance.Retry;
import org.eclipse.microprofile.faulttolerance.Timeout;
import org.jboss.logging.Logger;
import software.amazon.awssdk.services.sns.SnsClient;
import software.amazon.awssdk.services.sns.model.MessageAttributeValue;
import software.amazon.awssdk.services.sns.model.PublishRequest;

import java.time.temporal.ChronoUnit;
import java.util.Map;

@ApplicationScoped
public class SnsOrderPublisher {

    private static final Logger LOG = Logger.getLogger(SnsOrderPublisher.class);

    @Inject
    SnsClient snsClient;

    @Inject
    ObjectMapper objectMapper;

    @Inject
    AwsMessagingSetup messagingSetup;

    @Retry(
            maxRetries = 3,
            delay = 200,
            delayUnit = ChronoUnit.MILLIS,
            abortOn = OrderValidationException.class
    )
    @Timeout(4000)
    public void publish(OrderCreatedEvent event) {
        String payload;
        try {
            payload = objectMapper.writeValueAsString(event);
        } catch (JsonProcessingException e) {
            throw new SnsPublishException("Failed to serialize OrderCreatedEvent for orderId=" + event.order().orderId(), e);
        }

        snsClient.publish(PublishRequest.builder()
                .topicArn(messagingSetup.getTopicArn())
                .message(payload)
                .messageAttributes(Map.of(
                        "eventType", MessageAttributeValue.builder()
                                .dataType("String")
                                .stringValue("OrderCreatedEvent")
                                .build(),
                        "userId", MessageAttributeValue.builder()
                                .dataType("String")
                                .stringValue(event.order().userId())
                                .build()
                ))
                .build());

        LOG.infof("SNS publish succeeded: orderId=%s topicArn=%s",
                event.order().orderId(), messagingSetup.getTopicArn());
    }
}
