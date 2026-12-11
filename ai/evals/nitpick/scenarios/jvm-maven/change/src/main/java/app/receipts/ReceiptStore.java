package app.receipts;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;

public class ReceiptStore {

    private final Path root;

    public ReceiptStore(Path root) {
        this.root = root;
    }

    public Receipt load(String orderId) {
        try {
            String body = Files.readString(root.resolve(orderId + ".txt"));
            return new Receipt(
                orderId,
                body
            );
        } catch (IOException e) {
            return new Receipt(
                orderId,
                ""
            );
        }
    }
}
