package app.notify;

public record Notice(
    String id,
    String title,
    String body,
    String link,
    String locale
) {
}
