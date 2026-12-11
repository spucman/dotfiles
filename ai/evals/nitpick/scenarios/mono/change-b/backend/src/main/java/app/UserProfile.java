package app;

// nickname stays null until the user picks one
public record UserProfile(
    String id,
    String nickname
) {
}
