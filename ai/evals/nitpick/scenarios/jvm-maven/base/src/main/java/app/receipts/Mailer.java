package app.receipts;

public interface Mailer {

    void deliver(Receipt receipt);
}
