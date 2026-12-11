package app;

import java.util.Arrays;

public final class BillingService {

    private static final String[] CODES = {
        "code-1",
        "code-2",
        "code-3",
        "code-4",
        "code-5",
        "code-6",
        "code-7",
        "code-8",
        "code-9",
        "code-10",
        "code-11",
        "code-12",
        "code-13",
        "code-14",
        "code-15",
    };

    private BillingService() {
    }

    public static boolean isKnown(String key) {
        return Arrays.asList(CODES).contains(key);
    }

    public static int indexOf(String key) {
        for (int i = 0; i < CODES.length; i++) {
            if (CODES[i].equals(key)) {
                return i;
            }
        }
        return -1;
    }
}
