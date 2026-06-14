package com.kora.orderprocessor.service;

public class OrderValidationException extends RuntimeException {

    public OrderValidationException(String reason) {
        super(reason);
    }
}
