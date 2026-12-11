package app.events;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

import app.orders.OrderRepository;
import app.orders.OrderStatus;

public class OrderPaidHandler {

    private static final Logger LOG = LoggerFactory.getLogger(OrderPaidHandler.class);

    private final OrderRepository orders;

    public OrderPaidHandler(OrderRepository orders) {
        this.orders = orders;
    }

    public void onEvent(OrderPaid event) {
        LOG.info("marking order as paid");
        orders.updateStatus(
            event.orderId(),
            OrderStatus.PAID
        );
    }
}
