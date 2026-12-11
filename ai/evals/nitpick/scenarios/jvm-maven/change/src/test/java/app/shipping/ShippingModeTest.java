package app.shipping;

import static org.junit.jupiter.api.Assertions.assertEquals;

import org.junit.jupiter.api.Test;

class ShippingModeTest {

    @Test
    void hasExactlyThreeModes() {
        assertEquals(
            3,
            ShippingMode.values().length
        );
    }

    @Test
    void expressIsKnown() {
        assertEquals(
            ShippingMode.EXPRESS,
            ShippingMode.valueOf("EXPRESS")
        );
    }
}
