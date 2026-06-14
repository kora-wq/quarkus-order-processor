package com.kora.orderprocessor.model.event;

import com.kora.orderprocessor.model.Order;
import io.quarkus.runtime.annotations.RegisterForReflection;
import java.time.Instant;

@RegisterForReflection
public record OrderRejectedEvent(Order order, String reason, Instant rejectedAt) {}
