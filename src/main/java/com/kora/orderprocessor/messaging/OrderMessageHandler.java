package com.kora.orderprocessor.messaging;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.kora.orderprocessor.model.event.OrderCreatedEvent;
import com.kora.orderprocessor.model.event.OrderExecutedEvent;
import com.kora.orderprocessor.model.event.OrderRejectedEvent;
import com.kora.orderprocessor.service.OrderService;
import io.smallrye.common.annotation.RunOnVirtualThread;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import org.eclipse.microprofile.faulttolerance.Fallback;
import org.jboss.logging.Logger;
import software.amazon.awssdk.services.sqs.SqsClient;
import software.amazon.awssdk.services.sqs.model.DeleteMessageRequest;
import software.amazon.awssdk.services.sqs.model.Message;

@ApplicationScoped
public class OrderMessageHandler {

    private static final Logger LOG = Logger.getLogger(OrderMessageHandler.class);

    @Inject
    SqsClient sqsClient;

    @Inject
    OrderService orderService;

    @Inject
    ObjectMapper objectMapper;

    @RunOnVirtualThread
    @Fallback(fallbackMethod = "handleFallback")
    public void handle(String queueUrl, Message message) throws Exception {
        // SNS wraps the payload in an envelope when fanning out to SQS
        SnsMessageEnvelope envelope = objectMapper.readValue(message.body(), SnsMessageEnvelope.class);
        OrderCreatedEvent event = objectMapper.readValue(envelope.Message(), OrderCreatedEvent.class);

        Object result = orderService.processOrder(event);

        if (result instanceof OrderExecutedEvent executed) {
            LOG.infof("Order executed: orderId=%s executionPrice=%.4f",
                    executed.order().orderId(), executed.executionPrice());
        } else if (result instanceof OrderRejectedEvent rejected) {
            LOG.warnf("Order rejected: orderId=%s reason=%s",
                    rejected.order().orderId(), rejected.reason());
        }

        sqsClient.deleteMessage(DeleteMessageRequest.builder()
                .queueUrl(queueUrl)
                .receiptHandle(message.receiptHandle())
                .build());
    }

    public void handleFallback(String queueUrl, Message message) {
        LOG.errorf("Failed to process message %s after retries, leaving on queue", message.messageId());
    }
}
