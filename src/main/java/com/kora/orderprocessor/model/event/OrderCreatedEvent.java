package com.kora.orderprocessor.model.event;

import com.kora.orderprocessor.model.Order;
import io.quarkus.runtime.annotations.RegisterForReflection;

@RegisterForReflection
public record OrderCreatedEvent(Order order) {}
