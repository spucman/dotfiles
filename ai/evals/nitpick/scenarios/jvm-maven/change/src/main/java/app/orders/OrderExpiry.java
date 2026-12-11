package app.orders;

import java.time.Clock;
import java.time.Duration;
import java.time.Instant;

public class OrderExpiry {

    private static final Duration MAX_AGE = Duration.ofDays(14);

    private final Clock clock;

    public OrderExpiry(Clock clock) {
        this.clock = clock;
    }

    public boolean isExpired(Instant createdAt) {
        return createdAt.plus(MAX_AGE).isBefore(clock.instant());
    }
}
