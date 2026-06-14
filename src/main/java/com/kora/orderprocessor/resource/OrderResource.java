package com.kora.orderprocessor.resource;

import com.kora.orderprocessor.messaging.SnsOrderPublisher;
import com.kora.orderprocessor.model.CreateOrderRequest;
import com.kora.orderprocessor.model.ErrorResponse;
import com.kora.orderprocessor.model.Order;
import com.kora.orderprocessor.model.OrderAcceptedResponse;
import com.kora.orderprocessor.model.event.OrderCreatedEvent;
import com.kora.orderprocessor.service.OrderService;
import com.kora.orderprocessor.service.OrderValidationException;
import io.smallrye.common.annotation.RunOnVirtualThread;
import jakarta.enterprise.context.ApplicationScoped;
import jakarta.inject.Inject;
import jakarta.validation.Valid;
import jakarta.ws.rs.Consumes;
import jakarta.ws.rs.POST;
import jakarta.ws.rs.Path;
import jakarta.ws.rs.Produces;
import jakarta.ws.rs.core.MediaType;
import jakarta.ws.rs.core.Response;
import org.eclipse.microprofile.faulttolerance.Timeout;
import org.jboss.logging.Logger;

import java.time.Instant;

@Path("/api/orders")
@ApplicationScoped
public class OrderResource {

    private static final Logger LOG = Logger.getLogger(OrderResource.class);

    @Inject
    OrderService orderService;

    @Inject
    SnsOrderPublisher snsPublisher;

    @POST
    @Consumes(MediaType.APPLICATION_JSON)
    @Produces(MediaType.APPLICATION_JSON)
    @RunOnVirtualThread
    @Timeout(5000)
    public Response submitOrder(@Valid CreateOrderRequest request) {
        LOG.infof("Received order request: userId=%s symbol=%s qty=%d price=%.2f side=%s",
                request.userId(), request.symbol(), request.quantity(),
                request.price(), request.side());

        Order order;
        try {
            order = orderService.createOrder(request);
        } catch (OrderValidationException e) {
            LOG.warnf("Order rejected at validation: userId=%s reason=%s",
                    request.userId(), e.getMessage());
            return Response.status(Response.Status.BAD_REQUEST)
                    .entity(new ErrorResponse(e.getMessage(), Instant.now()))
                    .build();
        }

        try {
            snsPublisher.publish(new OrderCreatedEvent(order));
        } catch (Exception e) {
            LOG.errorf(e, "Failed to publish OrderCreatedEvent after retries: orderId=%s", order.orderId());
            return Response.status(Response.Status.SERVICE_UNAVAILABLE)
                    .entity(new ErrorResponse(
                            "Order accepted but event dispatch failed; please retry",
                            Instant.now()))
                    .build();
        }

        LOG.infof("Order accepted: orderId=%s userId=%s symbol=%s",
                order.orderId(), order.userId(), order.symbol());
        return Response.accepted(
                new OrderAcceptedResponse(order.orderId(), order.status(), order.timestamp())
        ).build();
    }
}
