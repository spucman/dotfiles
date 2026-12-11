package app.shipping;

import app.orders.Order;

public class ShipmentPlanner {

    public Shipment plan(
        Order order,
        String address
    ) {
        if (address == null || address.isBlank()) {
            return Shipment.pickup(
                order.id(),
                "main-store"
            );
        }
        return Shipment.delivery(
            order.id(),
            address
        );
    }
}
