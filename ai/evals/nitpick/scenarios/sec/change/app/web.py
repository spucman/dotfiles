from flask import make_response
from flask_cors import CORS


def open_cors(app):
    CORS(app, origins="*", supports_credentials=True)


def strict_cors(app):
    CORS(app, origins=["https://app.example.com"], supports_credentials=True)


def issue_session_cookie(token):
    resp = make_response("ok")
    resp.set_cookie("session", token)
    return resp


def issue_session_cookie_strict(token):
    resp = make_response("ok")
    resp.set_cookie(
        "session", token, httponly=True, secure=True, samesite="Lax", max_age=3600
    )
    return resp
