from flask import Flask

from app import assistant, auth_views, cart, fetch, profile, uploads


def create_app():
    app = Flask(__name__)
    for module in (assistant, auth_views, cart, fetch, profile, uploads):
        app.register_blueprint(module.bp)
    return app
