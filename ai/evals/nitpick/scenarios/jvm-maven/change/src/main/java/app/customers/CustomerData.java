package app.customers;

import java.time.Instant;

public record CustomerData(
    String id,
    String name,
    Instant createdAt
) {
}
