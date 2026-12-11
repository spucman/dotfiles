package app.reports;

import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

public final class ReportIndex {

    private final Map<String, List<String>> byCustomer = new TreeMap<>();

    public void add(
        String customerId,
        String reportId
    ) {
        byCustomer
            .computeIfAbsent(
                customerId,
                key -> new ArrayList<>()
            )
            .add(reportId);
    }

    public List<String> reportsFor(String customerId) {
        return byCustomer.getOrDefault(customerId, List.of());
    }
}
