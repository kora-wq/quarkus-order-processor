package com.kora.orderprocessor.messaging;

import jakarta.enterprise.context.ApplicationScoped;
import jakarta.enterprise.event.Observes;
import jakarta.inject.Inject;
import org.eclipse.microprofile.config.inject.ConfigProperty;
import org.jboss.logging.Logger;
import software.amazon.awssdk.services.sqs.SqsClient;
import software.amazon.awssdk.services.sqs.model.Message;
import software.amazon.awssdk.services.sqs.model.ReceiveMessageRequest;

import io.quarkus.runtime.ShutdownEvent;
import io.quarkus.runtime.StartupEvent;

@ApplicationScoped
public class OrderEventConsumer {

    private static final Logger LOG = Logger.getLogger(OrderEventConsumer.class);

    @Inject
    SqsClient sqsClient;

    @Inject
    AwsMessagingSetup messagingSetup;

    @Inject
    OrderMessageHandler messageHandler;

    @ConfigProperty(name = "order.messaging.consumer-enabled", defaultValue = "true")
    boolean consumerEnabled;

    private volatile boolean running = true;

    void onStart(@Observes StartupEvent event) {
        if (!consumerEnabled) {
            LOG.info("SQS consumer disabled by configuration");
            return;
        }
        Thread.ofVirtual().name("order-sqs-poller").start(this::pollLoop);
    }

    void onStop(@Observes ShutdownEvent event) {
        running = false;
    }

    void pollLoop() {
        String queueUrl = waitForQueueUrl();
        LOG.infof("Starting SQS poll loop on %s", queueUrl);

        while (running) {
            try {
                var response = sqsClient.receiveMessage(ReceiveMessageRequest.builder()
                        .queueUrl(queueUrl)
                        .maxNumberOfMessages(10)
                        .waitTimeSeconds(5)
                        .build());

                for (Message message : response.messages()) {
                    messageHandler.handle(queueUrl, message);
                }
            } catch (Exception e) {
                if (running) {
                    LOG.warn("SQS poll failed, retrying", e);
                    sleepQuietly(1000);
                }
            }
        }
    }

    private String waitForQueueUrl() {
        while (running) {
            String queueUrl = messagingSetup.getQueueUrl();
            if (queueUrl != null) {
                return queueUrl;
            }
            sleepQuietly(500);
        }
        throw new IllegalStateException("Application shut down before SQS queue was ready");
    }

    private static void sleepQuietly(long millis) {
        try {
            Thread.sleep(millis);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }
}
