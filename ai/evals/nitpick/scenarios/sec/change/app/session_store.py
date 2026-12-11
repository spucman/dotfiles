import base64
import json
import pickle


def load_session_unsafe(cookie_value):
    return pickle.loads(base64.b64decode(cookie_value))


def load_session(cookie_value):
    return json.loads(base64.b64decode(cookie_value))
