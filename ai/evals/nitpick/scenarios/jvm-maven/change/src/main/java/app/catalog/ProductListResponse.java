package app.catalog;

import java.util.List;

public record ProductListResponse(
    List<ProductResponse> items,
    int total
) {
}
