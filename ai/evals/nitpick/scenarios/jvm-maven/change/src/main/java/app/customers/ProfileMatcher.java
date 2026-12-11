package app.customers;

public class ProfileMatcher {

    public boolean matchesNickname(
        CustomerProfile profile,
        String candidate
    ) {
        return profile.nickname().equals(candidate);
    }
}
