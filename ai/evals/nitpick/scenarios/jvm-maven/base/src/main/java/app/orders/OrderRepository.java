package app.orders;

import java.util.Optional;

public interface OrderRepository {

    Optional<Order> findById(String id);

    void save(Order order);

    void updateStatus(
        String id,
        OrderStatus status
    );
}
