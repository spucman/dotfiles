from flask import Flask, jsonify, request

from service import accounts, auth, flags

app = Flask(__name__)


@app.before_request
def require_token():
    if request.path == "/healthz":
        return None
    if not auth.is_authorized(request.headers.get("Authorization")):
        return jsonify(error="unauthorized"), 401
    return None


@app.get("/healthz")
def healthz():
    return jsonify(status="ok")


@app.get("/v1/accounts/<int:account_id>")
def account(account_id):
    acct = accounts.get_account(account_id)
    if acct is None:
        return jsonify(error="not found"), 404
    return jsonify(id=acct["id"], name=acct["name"], plan=acct["plan_code"])


@app.get("/v1/accounts/<int:account_id>/legacy")
def account_legacy(account_id):
    acct = accounts.get_account(account_id)
    if acct is None:
        return jsonify(error="not found"), 404
    return jsonify(account_id=acct["id"], account_name=acct["name"])


if flags.is_enabled("new_billing"):

    @app.get("/v1/billing/invoices")
    def invoices():
        return jsonify(invoices=[])
