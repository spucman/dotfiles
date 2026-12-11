package app.notify;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

public class EmailSender extends Sender {

    private static final Logger LOG = LoggerFactory.getLogger(EmailSender.class);

    @Override
    public void send(
        Notice notice,
        String address
    ) {
        LOG.info(
            "email to {}: {}",
            address,
            notice.title()
        );
    }
}
