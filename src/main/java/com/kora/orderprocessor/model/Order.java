package com.kora.orderprocessor.model;

import io.quarkus.runtime.annotations.RegisterForReflection;
import java.time.Instant;

@RegisterForReflection
public record Order(
        String orderId,
        String userId,
        String symbol,
        int quantity,
        double price,
        OrderSide side,
        OrderStatus status,
        Instant timestamp
) {}
