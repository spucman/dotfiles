package app.customers;

import java.util.Objects;

public class RegionPolicy {

    public boolean sameRegion(
        CustomerProfile profile,
        String region
    ) {
        return Objects.equals(
            profile.region(),
            region
        );
    }

    public boolean isEuropean(CustomerProfile profile) {
        return "EU".equals(profile.region());
    }
}
