package app.orders;

final class TestOrders {

    private TestOrders() {
    }

    static Order paid(long totalCents) {
        return new Order(
            "o-" + totalCents,
            "c-1",
            totalCents,
            OrderStatus.PAID
        );
    }
}
