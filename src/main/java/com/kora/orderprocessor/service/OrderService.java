package com.kora.orderprocessor.service;

import com.kora.orderprocessor.model.CreateOrderRequest;
import com.kora.orderprocessor.model.Order;
import com.kora.orderprocessor.model.OrderSide;
import com.kora.orderprocessor.model.OrderStatus;
import com.kora.orderprocessor.model.event.OrderCreatedEvent;
import com.kora.orderprocessor.model.event.OrderExecutedEvent;
import com.kora.orderprocessor.model.event.OrderRejectedEvent;
import jakarta.enterprise.context.ApplicationScoped;
import org.eclipse.microprofile.config.inject.ConfigProperty;
import org.jboss.logging.Logger;

import java.time.Instant;
import java.util.UUID;
import java.util.concurrent.ThreadLocalRandom;

@ApplicationScoped
public class OrderService {

    private static final Logger LOG = Logger.getLogger(OrderService.class);

    @ConfigProperty(name = "order.service.max-notional-value", defaultValue = "1000000.0")
    double maxNotionalValue;

    @ConfigProperty(name = "order.service.mock-balance-per-user", defaultValue = "500000.0")
    double mockBalancePerUser;

    /**
     * Validates and creates a PENDING order from an HTTP request.
     * Throws OrderValidationException if validation or mock balance check fails.
     */
    public Order createOrder(CreateOrderRequest request) {
        validateRequest(request);
        checkMockBalance(request.userId(), request.quantity(), request.price());

        Order order = new Order(
                UUID.randomUUID().toString(),
                request.userId(),
                request.symbol(),
                request.quantity(),
                request.price(),
                request.side(),
                OrderStatus.PENDING,
                Instant.now()
        );

        LOG.infof("Order created: %s %d %s @ %.2f (orderId=%s)",
                order.side(), order.quantity(), order.symbol(), order.price(), order.orderId());
        return order;
    }

    /**
     * Processes an OrderCreatedEvent from the SQS consumer.
     * Simulates execution with ±1% price slippage.
     * Returns an executed or rejected event depending on outcome.
     */
    public Object processOrder(OrderCreatedEvent event) {
        Order order = event.order();
        try {
            validateOrder(order);
            checkMockBalance(order.userId(), order.quantity(), order.price());

            double slippage = ThreadLocalRandom.current().nextDouble(0.0, 0.01);
            double executionPrice = order.side() == OrderSide.BUY
                    ? order.price() * (1.0 + slippage)
                    : order.price() * (1.0 - slippage);

            Order executed = withStatus(order, OrderStatus.EXECUTED);
            OrderExecutedEvent result = new OrderExecutedEvent(executed, executionPrice, Instant.now());

            LOG.infof("Order executed: orderId=%s executionPrice=%.4f slippage=%.4f%%",
                    order.orderId(), executionPrice, slippage * 100);
            return result;

        } catch (OrderValidationException e) {
            Order rejected = withStatus(order, OrderStatus.REJECTED);
            OrderRejectedEvent result = new OrderRejectedEvent(rejected, e.getMessage(), Instant.now());
            LOG.warnf("Order rejected: orderId=%s reason=%s", order.orderId(), e.getMessage());
            return result;
        }
    }

    private void validateRequest(CreateOrderRequest request) {
        if (request.quantity() <= 0) {
            throw new OrderValidationException("quantity must be greater than 0, got: " + request.quantity());
        }
        if (request.price() <= 0.0) {
            throw new OrderValidationException("price must be greater than 0, got: " + request.price());
        }
        if (request.userId() == null || request.userId().isBlank()) {
            throw new OrderValidationException("userId must not be blank");
        }
        if (request.symbol() == null || request.symbol().isBlank()) {
            throw new OrderValidationException("symbol must not be blank");
        }
    }

    private void validateOrder(Order order) {
        if (order.quantity() <= 0) {
            throw new OrderValidationException("quantity must be greater than 0");
        }
        if (order.price() <= 0.0) {
            throw new OrderValidationException("price must be greater than 0");
        }
    }

    private void checkMockBalance(String userId, int quantity, double price) {
        double notional = quantity * price;
        if (notional > maxNotionalValue) {
            throw new OrderValidationException(
                    String.format("notional value %.2f exceeds maximum allowed %.2f", notional, maxNotionalValue));
        }
        // Each user has a fixed mock balance; notional must not exceed it
        if (notional > mockBalancePerUser) {
            throw new OrderValidationException(
                    String.format("notional value %.2f exceeds mock account balance %.2f for user %s",
                            notional, mockBalancePerUser, userId));
        }
    }

    private static Order withStatus(Order order, OrderStatus status) {
        return new Order(
                order.orderId(),
                order.userId(),
                order.symbol(),
                order.quantity(),
                order.price(),
                order.side(),
                status,
                order.timestamp()
        );
    }
}
