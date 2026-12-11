package app.checkout;

import app.billing.Invoice;
import app.billing.InvoiceRepository;
import app.inventory.InventoryRepository;
import app.orders.Order;
import app.orders.OrderRepository;
import app.orders.OrderStatus;

public class CheckoutService {

    private final OrderRepository orders;
    private final InventoryRepository inventory;
    private final InvoiceRepository invoices;

    public CheckoutService(
        OrderRepository orders,
        InventoryRepository inventory,
        InvoiceRepository invoices
    ) {
        this.orders = orders;
        this.inventory = inventory;
        this.invoices = invoices;
    }

    public void checkout(Order order) {
        orders.save(order);
        inventory.reserve(order.id());
        invoices.save(new Invoice(
            order.id(),
            order.totalCents()
        ));
    }

    public void reopen(Order order) {
        orders.updateStatus(
            order.id(),
            OrderStatus.NEW
        );
        inventory.release(order.id());
        invoices.markVoid(order.id());
    }
}
