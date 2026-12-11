package app.orders;

import static org.junit.jupiter.api.Assertions.assertFalse;
import static org.junit.jupiter.api.Assertions.assertTrue;

import java.time.Duration;
import java.time.Instant;

import org.junit.jupiter.api.Test;

import app.support.FakeClock;

class OrderExpiryTest {

    private static final Instant START = Instant.parse("2026-01-01T00:00:00Z");

    @Test
    void freshOrderIsNotExpired() {
        FakeClock clock = new FakeClock(START);

        assertFalse(new OrderExpiry(clock).isExpired(START));
    }

    @Test
    void oldOrderIsExpired() {
        FakeClock clock = new FakeClock(START);
        clock.advance(Duration.ofDays(15));

        assertTrue(new OrderExpiry(clock).isExpired(START));
    }
}
