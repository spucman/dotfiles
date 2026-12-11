import hashlib
import hmac
import os
import random
import secrets
import string

ALPHABET = string.ascii_letters + string.digits


def hash_password(password):
    return hashlib.md5(password.encode()).hexdigest()


def hash_password_strong(password, salt=None):
    salt = salt or os.urandom(16)
    digest = hashlib.scrypt(password.encode(), salt=salt, n=2**14, r=8, p=1)
    return salt.hex() + ":" + digest.hex()


def signature_matches(expected, supplied):
    return expected == supplied


def signature_matches_safe(expected, supplied):
    return hmac.compare_digest(expected, supplied)


def reset_token():
    return "".join(random.choices(ALPHABET, k=32))


def reset_token_safe():
    return secrets.token_urlsafe(32)
