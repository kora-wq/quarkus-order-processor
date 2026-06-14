package com.kora.orderprocessor.model;

import io.quarkus.runtime.annotations.RegisterForReflection;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.Size;

@RegisterForReflection
public record CreateOrderRequest(
        @NotBlank(message = "userId must not be blank")
        String userId,

        @NotBlank(message = "symbol must not be blank")
        @Size(min = 1, max = 10, message = "symbol must be 1-10 characters")
        String symbol,

        @Positive(message = "quantity must be greater than 0")
        int quantity,

        @Positive(message = "price must be greater than 0")
        double price,

        @NotNull(message = "side must be BUY or SELL")
        OrderSide side
) {}
