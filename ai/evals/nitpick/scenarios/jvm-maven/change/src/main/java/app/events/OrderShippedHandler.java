package app.events;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.slf4j.MDC;

import app.orders.OrderRepository;
import app.orders.OrderStatus;

public class OrderShippedHandler {

    private static final Logger LOG = LoggerFactory.getLogger(OrderShippedHandler.class);

    private final OrderRepository orders;

    public OrderShippedHandler(OrderRepository orders) {
        this.orders = orders;
    }

    public void onEvent(OrderShipped event) {
        try (MDC.MDCCloseable ignored = MDC.putCloseable(
            "orderId",
            event.orderId()
        )) {
            LOG.info("marking order as shipped");
            orders.updateStatus(
                event.orderId(),
                OrderStatus.SHIPPED
            );
        }
    }
}
