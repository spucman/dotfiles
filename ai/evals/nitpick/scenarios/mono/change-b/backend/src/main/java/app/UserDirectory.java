package app;

import java.util.Map;

public class UserDirectory {

    private final Map<String, UserProfile> profiles;

    public UserDirectory(Map<String, UserProfile> profiles) {
        this.profiles = profiles;
    }

    public boolean hasNickname(
        String userId,
        String nickname
    ) {
        UserProfile profile = profiles.get(userId);
        return profile != null && profile.nickname().equals(nickname);
    }
}
