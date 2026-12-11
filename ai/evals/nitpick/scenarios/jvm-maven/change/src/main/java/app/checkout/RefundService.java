package app.checkout;

import org.springframework.transaction.annotation.Transactional;

import app.billing.InvoiceRepository;
import app.inventory.InventoryRepository;
import app.orders.Order;
import app.orders.OrderRepository;
import app.orders.OrderStatus;

public class RefundService {

    private final OrderRepository orders;
    private final InventoryRepository inventory;
    private final InvoiceRepository invoices;

    public RefundService(
        OrderRepository orders,
        InventoryRepository inventory,
        InvoiceRepository invoices
    ) {
        this.orders = orders;
        this.inventory = inventory;
        this.invoices = invoices;
    }

    @Transactional
    public void refund(Order order) {
        invoices.markVoid(order.id());
        orders.updateStatus(
            order.id(),
            OrderStatus.NEW
        );
        inventory.release(order.id());
    }
}
