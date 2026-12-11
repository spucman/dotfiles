package app.billing;

public record Invoice(
    String orderId,
    long amountCents
) {
}
