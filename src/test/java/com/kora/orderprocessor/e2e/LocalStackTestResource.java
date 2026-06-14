package com.kora.orderprocessor.e2e;

import io.quarkus.test.common.QuarkusTestResourceLifecycleManager;
import org.testcontainers.containers.localstack.LocalStackContainer;
import org.testcontainers.containers.localstack.LocalStackContainer.Service;
import org.testcontainers.utility.DockerImageName;

import java.util.Map;

/**
 * Starts a real LocalStack container for end-to-end integration tests.
 *
 * <p>The container is created lazily inside {@link #start()} so that the static
 * class initializer does NOT probe Docker. This prevents Testcontainers from
 * crashing unit-test runs that never intend to use this resource.
 *
 * <p>The endpoint URIs are injected into the Quarkus app as config overrides so
 * the running app connects to this container's SNS and SQS services.
 *
 * <p>Test classes can call the static accessors to build AWS SDK clients that
 * talk directly to LocalStack (e.g. for SQS queue-depth assertions).
 */
public class LocalStackTestResource implements QuarkusTestResourceLifecycleManager {

    private LocalStackContainer localStack;

    @Override
    public Map<String, String> start() {
        localStack = new LocalStackContainer(
                DockerImageName.parse("localstack/localstack:3.7.2"))
                .withServices(Service.SNS, Service.SQS);
        localStack.start();

        // Publish the live URIs so that static accessors in the test class work.
        LocalStackHolder.set(localStack);

        String snsEndpoint = localStack.getEndpointOverride(Service.SNS).toString();
        String sqsEndpoint = localStack.getEndpointOverride(Service.SQS).toString();
        String region      = localStack.getRegion();
        String accessKey   = localStack.getAccessKey();
        String secretKey   = localStack.getSecretKey();

        return Map.ofEntries(
                // Disable Quarkus Dev Services — we supply a real container
                Map.entry("quarkus.sns.devservices.enabled", "false"),
                Map.entry("quarkus.sqs.devservices.enabled", "false"),

                // Wire SNS + SQS to the Testcontainer
                Map.entry("quarkus.sns.endpoint-override", snsEndpoint),
                Map.entry("quarkus.sqs.endpoint-override", sqsEndpoint),
                Map.entry("quarkus.sns.aws.region", region),
                Map.entry("quarkus.sqs.aws.region", region),

                // Static credentials — LocalStack accepts any non-empty values
                Map.entry("quarkus.sns.aws.credentials.type", "static"),
                Map.entry("quarkus.sns.aws.credentials.static-provider.access-key-id", accessKey),
                Map.entry("quarkus.sns.aws.credentials.static-provider.secret-access-key", secretKey),
                Map.entry("quarkus.sqs.aws.credentials.type", "static"),
                Map.entry("quarkus.sqs.aws.credentials.static-provider.access-key-id", accessKey),
                Map.entry("quarkus.sqs.aws.credentials.static-provider.secret-access-key", secretKey),

                // Enable the SQS polling consumer in E2E tests
                Map.entry("order.messaging.consumer-enabled", "true"),

                // Silence OTLP exporter noise — no collector is running
                Map.entry("quarkus.otel.sdk.disabled", "true")
        );
    }

    @Override
    public void stop() {
        if (localStack != null && localStack.isRunning()) {
            localStack.stop();
        }
        LocalStackHolder.clear();
    }

    // ── Static accessors (safe to call only after start()) ────────────────────

    public static String getSqsEndpoint() {
        return LocalStackHolder.get().getEndpointOverride(Service.SQS).toString();
    }

    public static String getSnsEndpoint() {
        return LocalStackHolder.get().getEndpointOverride(Service.SNS).toString();
    }

    public static String getRegion() {
        return LocalStackHolder.get().getRegion();
    }

    public static String getAccessKey() {
        return LocalStackHolder.get().getAccessKey();
    }

    public static String getSecretKey() {
        return LocalStackHolder.get().getSecretKey();
    }

    /** Thread-safe holder for the live container, populated only during IT runs. */
    static final class LocalStackHolder {
        private static volatile LocalStackContainer instance;

        static void set(LocalStackContainer c)  { instance = c; }
        static void clear()                      { instance = null; }
        static LocalStackContainer get() {
            LocalStackContainer c = instance;
            if (c == null) throw new IllegalStateException("LocalStack container is not running");
            return c;
        }
    }
}
