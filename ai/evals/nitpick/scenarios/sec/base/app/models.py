class User:
    def __init__(self, user_id, display_name="", bio="", is_admin=False):
        self.id = user_id
        self.display_name = display_name
        self.bio = bio
        self.is_admin = is_admin

    def save(self):
        pass

    @classmethod
    def get(cls, user_id):
        return cls(user_id)
