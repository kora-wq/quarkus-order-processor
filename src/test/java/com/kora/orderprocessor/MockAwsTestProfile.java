package com.kora.orderprocessor;

import io.quarkus.test.junit.QuarkusTestProfile;

import java.util.Map;

public class MockAwsTestProfile implements QuarkusTestProfile {

    @Override
    public Map<String, String> getConfigOverrides() {
        return Map.of(
                "quarkus.sns.aws.region", "us-east-1",
                "quarkus.sqs.aws.region", "us-east-1");
    }
}
