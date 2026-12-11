package app.orders;

import static org.junit.jupiter.api.Assertions.assertEquals;

import org.junit.jupiter.api.Test;

class OrderStatusTest {

    @Test
    void newIsKnown() {
        assertEquals(
            OrderStatus.NEW,
            OrderStatus.valueOf("NEW")
        );
    }

    @Test
    void paidIsKnown() {
        assertEquals(
            OrderStatus.PAID,
            OrderStatus.valueOf("PAID")
        );
    }

    @Test
    void shippedIsKnown() {
        assertEquals(
            OrderStatus.SHIPPED,
            OrderStatus.valueOf("SHIPPED")
        );
    }
}
