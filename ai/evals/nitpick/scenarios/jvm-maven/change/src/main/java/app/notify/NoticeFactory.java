package app.notify;

public class NoticeFactory {

    public Notice paid(String orderId) {
        return new Notice(
            orderId,
            "Order paid",
            null,
            null,
            null
        );
    }

    public Notice shipped(String orderId) {
        return new Notice(
            orderId,
            "Order shipped",
            null,
            null,
            null
        );
    }
}
