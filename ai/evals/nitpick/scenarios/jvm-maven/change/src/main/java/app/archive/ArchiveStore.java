package app.archive;

import java.io.IOException;
import java.nio.file.Files;
import java.nio.file.Path;

public class ArchiveStore {

    private final Path root;

    public ArchiveStore(Path root) {
        this.root = root;
    }

    public byte[] read(String orderId) throws IOException {
        return Files.readAllBytes(root.resolve(orderId + ".zip"));
    }
}
