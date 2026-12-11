package app.orders;

public record Order(
    String id,
    String customerId,
    long totalCents,
    OrderStatus status
) {
}
