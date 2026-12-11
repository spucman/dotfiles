package app.orders;

import java.util.List;

public class OrderTotals {

    public long sum(List<Order> orders) {
        return orders.stream().mapToLong(Order::totalCents).sum();
    }
}
