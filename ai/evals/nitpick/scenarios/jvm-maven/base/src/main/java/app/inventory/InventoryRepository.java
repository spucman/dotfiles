package app.inventory;

public interface InventoryRepository {

    void reserve(String orderId);

    void release(String orderId);
}
