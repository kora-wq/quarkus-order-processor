package com.kora.orderprocessor.messaging;

import io.quarkus.runtime.annotations.RegisterForReflection;

/**
 * Represents the JSON envelope SNS wraps around messages when delivering to SQS.
 * The actual application payload is in the {@code Message} field as a JSON string.
 */
@RegisterForReflection
public record SnsMessageEnvelope(String Type, String Message, String Subject) {}
