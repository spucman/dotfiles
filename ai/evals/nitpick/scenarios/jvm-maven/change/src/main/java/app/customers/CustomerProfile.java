package app.customers;

// nickname stays null until the customer picks one
public record CustomerProfile(
    String id,
    String nickname,
    String region
) {
}
