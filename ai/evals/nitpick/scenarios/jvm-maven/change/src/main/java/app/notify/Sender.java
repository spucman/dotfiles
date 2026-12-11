package app.notify;

public abstract class Sender {

    public abstract void send(
        Notice notice,
        String address
    );
}
