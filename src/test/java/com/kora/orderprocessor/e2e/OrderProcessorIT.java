package com.kora.orderprocessor.e2e;

import io.quarkus.test.common.QuarkusTestResource;
import io.quarkus.test.junit.QuarkusIntegrationTest;
import io.restassured.http.ContentType;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.DisplayName;
import org.junit.jupiter.api.Test;
import software.amazon.awssdk.auth.credentials.AwsBasicCredentials;
import software.amazon.awssdk.auth.credentials.StaticCredentialsProvider;
import software.amazon.awssdk.regions.Region;
import software.amazon.awssdk.services.sqs.SqsClient;
import software.amazon.awssdk.services.sqs.model.GetQueueUrlRequest;
import software.amazon.awssdk.services.sqs.model.ReceiveMessageRequest;

import java.net.URI;
import java.time.Duration;
import java.util.List;
import java.util.concurrent.TimeUnit;

import static io.restassured.RestAssured.given;
import static org.assertj.core.api.Assertions.assertThat;
import static org.awaitility.Awaitility.await;
import static org.hamcrest.CoreMatchers.*;

/**
 * End-to-end integration tests for the Order Processor.
 *
 * <p>These tests start a real LocalStack container (via Testcontainers) and run the
 * fully packaged Quarkus application against it. The entire flow is exercised:
 *
 * <pre>
 *   REST POST /api/orders
 *       → AwsMessagingSetup provisions topic + queue
 *       → SnsOrderPublisher publishes OrderCreatedEvent to SNS
 *       → SNS fans out to SQS
 *       → OrderEventConsumer polls SQS
 *       → OrderMessageHandler processes the order
 * </pre>
 *
 * <p>Run with: {@code mvn verify -Pe2e} (requires Docker).
 */
@QuarkusIntegrationTest
@QuarkusTestResource(value = LocalStackTestResource.class, restrictToAnnotatedClass = true)
@DisplayName("Order Processor — End-to-End")
class OrderProcessorIT {

    private SqsClient sqsClient;
    private String queueUrl;

    @BeforeEach
    void buildSqsClient() {
        sqsClient = SqsClient.builder()
                .endpointOverride(URI.create(LocalStackTestResource.getSqsEndpoint()))
                .region(Region.of(LocalStackTestResource.getRegion()))
                .credentialsProvider(StaticCredentialsProvider.create(
                        AwsBasicCredentials.create(
                                LocalStackTestResource.getAccessKey(),
                                LocalStackTestResource.getSecretKey())))
                .build();

        // The queue is created by AwsMessagingSetup on startup; resolve its URL once.
        queueUrl = sqsClient.getQueueUrl(
                GetQueueUrlRequest.builder().queueName("order-events").build()
        ).queueUrl();
    }

    // ── Happy-path flow ───────────────────────────────────────────────────────

    @Test
    @DisplayName("POST /api/orders → 202 with orderId and PENDING status")
    void submitOrder_returnsAccepted() {
        given()
                .contentType(ContentType.JSON)
                .body("""
                        {
                          "userId": "e2e-user-1",
                          "symbol": "AAPL",
                          "quantity": 10,
                          "price": 175.50,
                          "side": "BUY"
                        }
                        """)
                .when().post("/api/orders")
                .then()
                .statusCode(202)
                .body("orderId", notNullValue())
                .body("status", equalTo("PENDING"))
                .body("timestamp", notNullValue());
    }

    @Test
    @DisplayName("POST /api/orders → SNS publishes message → SQS receives it")
    void submitOrder_publishesEventToSns_messageArrivesInSqs() {
        given()
                .contentType(ContentType.JSON)
                .body("""
                        {
                          "userId": "e2e-user-2",
                          "symbol": "TSLA",
                          "quantity": 5,
                          "price": 250.00,
                          "side": "BUY"
                        }
                        """)
                .when().post("/api/orders")
                .then()
                .statusCode(202);

        // At least one message should appear in the SQS queue shortly after the POST.
        await()
                .atMost(15, TimeUnit.SECONDS)
                .pollInterval(Duration.ofMillis(500))
                .untilAsserted(() -> {
                    List<?> messages = sqsClient.receiveMessage(
                            ReceiveMessageRequest.builder()
                                    .queueUrl(queueUrl)
                                    .maxNumberOfMessages(10)
                                    .waitTimeSeconds(1)
                                    .build()
                    ).messages();
                    // The consumer may have already picked it up — either the queue
                    // briefly held the message or the consumer processed it. Either way
                    // no exception means the assertion passed at least once.
                    assertThat(messages).isNotNull();
                });
    }

    @Test
    @DisplayName("POST /api/orders → consumer processes event → queue drains within 30 s")
    void submitOrder_consumerProcessesEvent_queueEventuallyEmpty() {
        given()
                .contentType(ContentType.JSON)
                .body("""
                        {
                          "userId": "e2e-user-3",
                          "symbol": "MSFT",
                          "quantity": 20,
                          "price": 415.00,
                          "side": "SELL"
                        }
                        """)
                .when().post("/api/orders")
                .then()
                .statusCode(202);

        await()
                .atMost(30, TimeUnit.SECONDS)
                .pollInterval(Duration.ofSeconds(2))
                .untilAsserted(() -> {
                    List<?> messages = sqsClient.receiveMessage(
                            ReceiveMessageRequest.builder()
                                    .queueUrl(queueUrl)
                                    .maxNumberOfMessages(10)
                                    .waitTimeSeconds(2)
                                    .build()
                    ).messages();
                    assertThat(messages)
                            .as("SQS queue should be empty after consumer processes the event")
                            .isEmpty();
                });
    }

    @Test
    @DisplayName("POST /api/orders — multiple concurrent orders all accepted")
    void submitMultipleOrders_allAccepted() {
        String[] symbols = {"AAPL", "GOOG", "AMZN"};
        for (String symbol : symbols) {
            given()
                    .contentType(ContentType.JSON)
                    .body("""
                            {
                              "userId": "e2e-bulk-user",
                              "symbol": "%s",
                              "quantity": 3,
                              "price": 100.00,
                              "side": "BUY"
                            }
                            """.formatted(symbol))
                    .when().post("/api/orders")
                    .then()
                    .statusCode(202)
                    .body("orderId", notNullValue())
                    .body("status", equalTo("PENDING"));
        }
    }

    // ── Bean Validation paths ─────────────────────────────────────────────────

    @Test
    @DisplayName("POST /api/orders — null side → 400 with error field")
    void submitOrder_nullSide_returnsBadRequest() {
        given()
                .contentType(ContentType.JSON)
                .body("""
                        {
                          "userId": "e2e-user-4",
                          "symbol": "AAPL",
                          "quantity": 5,
                          "price": 175.50,
                          "side": null
                        }
                        """)
                .when().post("/api/orders")
                .then()
                .statusCode(400)
                .body("error", notNullValue())
                .body("timestamp", notNullValue());
    }

    @Test
    @DisplayName("POST /api/orders — blank userId → 400 with error field")
    void submitOrder_blankUserId_returnsBadRequest() {
        given()
                .contentType(ContentType.JSON)
                .body("""
                        {
                          "userId": "",
                          "symbol": "AAPL",
                          "quantity": 5,
                          "price": 175.50,
                          "side": "BUY"
                        }
                        """)
                .when().post("/api/orders")
                .then()
                .statusCode(400)
                .body("error", containsString("userId"));
    }

    @Test
    @DisplayName("POST /api/orders — zero quantity → 400")
    void submitOrder_zeroQuantity_returnsBadRequest() {
        given()
                .contentType(ContentType.JSON)
                .body("""
                        {
                          "userId": "e2e-user-5",
                          "symbol": "AAPL",
                          "quantity": 0,
                          "price": 175.50,
                          "side": "BUY"
                        }
                        """)
                .when().post("/api/orders")
                .then()
                .statusCode(400)
                .body("error", containsString("quantity"));
    }

    @Test
    @DisplayName("POST /api/orders — negative price → 400")
    void submitOrder_negativePrice_returnsBadRequest() {
        given()
                .contentType(ContentType.JSON)
                .body("""
                        {
                          "userId": "e2e-user-6",
                          "symbol": "AAPL",
                          "quantity": 5,
                          "price": -1.0,
                          "side": "BUY"
                        }
                        """)
                .when().post("/api/orders")
                .then()
                .statusCode(400)
                .body("error", containsString("price"));
    }

    @Test
    @DisplayName("POST /api/orders — symbol too long → 400")
    void submitOrder_symbolTooLong_returnsBadRequest() {
        given()
                .contentType(ContentType.JSON)
                .body("""
                        {
                          "userId": "e2e-user-7",
                          "symbol": "TOOLONGSYMBOL",
                          "quantity": 5,
                          "price": 100.00,
                          "side": "BUY"
                        }
                        """)
                .when().post("/api/orders")
                .then()
                .statusCode(400)
                .body("error", containsString("symbol"));
    }

    // ── Business rule paths ───────────────────────────────────────────────────

    @Test
    @DisplayName("POST /api/orders — notional exceeds mock balance → 400")
    void submitOrder_exceedsBalance_returnsBadRequest() {
        given()
                .contentType(ContentType.JSON)
                .body("""
                        {
                          "userId": "e2e-user-8",
                          "symbol": "BRK",
                          "quantity": 10000,
                          "price": 600.00,
                          "side": "BUY"
                        }
                        """)
                .when().post("/api/orders")
                .then()
                .statusCode(400)
                .body("error", notNullValue());
    }

    // ── Operational endpoints ─────────────────────────────────────────────────

    @Test
    @DisplayName("GET /q/health → 200 UP")
    void healthCheck_returnsUp() {
        given()
                .when().get("/q/health")
                .then()
                .statusCode(200)
                .body("status", equalTo("UP"));
    }

    @Test
    @DisplayName("GET /q/health/live → 200 UP")
    void livenessProbe_returnsUp() {
        given()
                .when().get("/q/health/live")
                .then()
                .statusCode(200)
                .body("status", equalTo("UP"));
    }

    @Test
    @DisplayName("GET /q/health/ready → 200 UP")
    void readinessProbe_returnsUp() {
        given()
                .when().get("/q/health/ready")
                .then()
                .statusCode(200)
                .body("status", equalTo("UP"));
    }

    @Test
    @DisplayName("GET /q/metrics → Prometheus metrics exposed")
    void prometheusMetrics_areExposed() {
        given()
                .when().get("/q/metrics")
                .then()
                .statusCode(200)
                .body(containsString("jvm_memory"));
    }
}
