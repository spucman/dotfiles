package app.orders;

import static org.junit.jupiter.api.Assertions.assertEquals;

import java.util.List;

import org.junit.jupiter.api.Test;

class OrderTotalsTest {

    @Test
    void sumsAllOrders() {
        List<Order> orders = List.of(
            TestOrders.paid(100),
            TestOrders.paid(250)
        );

        assertEquals(
            350,
            new OrderTotals().sum(orders)
        );
    }
}
