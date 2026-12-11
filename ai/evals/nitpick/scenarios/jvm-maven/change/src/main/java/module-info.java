module app.core {
    requires org.slf4j;
    requires spring.tx;

    exports app.notify;
    exports app.orders;
    exports app.reports;

    provides app.notify.Sender with
        app.notify.EmailSender,
        app.notify.SmsSender;
}
