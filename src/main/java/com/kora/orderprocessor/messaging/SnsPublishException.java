package com.kora.orderprocessor.messaging;

public class SnsPublishException extends RuntimeException {

    public SnsPublishException(String message, Throwable cause) {
        super(message, cause);
    }
}
