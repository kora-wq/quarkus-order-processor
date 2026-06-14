package com.kora.orderprocessor.model;

import io.quarkus.runtime.annotations.RegisterForReflection;
import java.time.Instant;

@RegisterForReflection
public record ErrorResponse(String error, Instant timestamp) {}
