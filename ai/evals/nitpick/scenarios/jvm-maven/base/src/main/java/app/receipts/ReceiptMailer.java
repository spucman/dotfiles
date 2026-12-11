package app.receipts;

import java.io.IOException;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

public class ReceiptMailer {

    private static final Logger LOG = LoggerFactory.getLogger(ReceiptMailer.class);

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
        try {
            Receipt receipt = store.load(orderId);
            mailer.deliver(receipt);
        } catch (IOException e) {
            LOG.warn(
                "receipt {} unavailable, will retry",
                orderId,
                e
            );
        }
    }
}
