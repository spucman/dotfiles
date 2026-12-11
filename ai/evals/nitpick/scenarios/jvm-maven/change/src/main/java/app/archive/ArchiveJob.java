package app.archive;

import java.io.IOException;
import java.io.UncheckedIOException;
import java.util.function.Consumer;

public class ArchiveJob {

    private final ArchiveStore store;
    private final Consumer<byte[]> target;

    public ArchiveJob(
        ArchiveStore store,
        Consumer<byte[]> target
    ) {
        this.store = store;
        this.target = target;
    }

    public void restore(String orderId) {
        try {
            byte[] data = store.read(orderId);
            target.accept(data);
        } catch (IOException e) {
            throw new UncheckedIOException(
                "archive " + orderId + " unreadable",
                e
            );
        }
    }
}
