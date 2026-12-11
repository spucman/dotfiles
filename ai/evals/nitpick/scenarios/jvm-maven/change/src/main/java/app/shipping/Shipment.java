package app.shipping;

public record Shipment(
    String orderId,
    ShippingMode mode,
    String address,
    String pickupPoint
) {

    public static Shipment pickup(
        String orderId,
        String pickupPoint
    ) {
        return new Shipment(
            orderId,
            ShippingMode.PICKUP,
            null,
            pickupPoint
        );
    }

    public static Shipment delivery(
        String orderId,
        String address
    ) {
        return new Shipment(
            orderId,
            ShippingMode.STANDARD,
            address,
            null
        );
    }
}
