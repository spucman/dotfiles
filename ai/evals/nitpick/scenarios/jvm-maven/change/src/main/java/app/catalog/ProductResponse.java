package app.catalog;

public record ProductResponse(
    String sku,
    String name,
    long priceCents
) {
}
