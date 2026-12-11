package app.receipts;

public class ReceiptMailer {

    private final ReceiptStore store;
    private final Mailer mailer;

    public ReceiptMailer(
        ReceiptStore store,
        Mailer mailer
    ) {
        this.store = store;
        this.mailer = mailer;
    }

    public void send(String orderId) {
        Receipt receipt = store.load(orderId);
        mailer.deliver(receipt);
    }
}
