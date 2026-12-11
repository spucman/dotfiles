package app.billing;

public interface InvoiceRepository {

    void save(Invoice invoice);

    void markVoid(String orderId);
}
