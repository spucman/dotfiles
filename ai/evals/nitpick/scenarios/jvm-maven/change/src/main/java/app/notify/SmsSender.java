package app.notify;

import org.slf4j.Logger;
import org.slf4j.LoggerFactory;

public class SmsSender extends Sender {

    private static final Logger LOG = LoggerFactory.getLogger(SmsSender.class);

    @Override
    public void send(
        Notice notice,
        String address
    ) {
        LOG.info(
            "sms to {}: {}",
            address,
            notice.title()
        );
    }
}
