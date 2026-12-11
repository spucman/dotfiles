from flask import Flask, jsonify, request

from service import accounts, auth, config, flags, webhooks

app = Flask(__name__)


@app.before_request
def require_token():
    if request.path == "/healthz":
        return None
    if not auth.is_authorized(request.headers.get("Authorization")):
        return jsonify(error="unauthorized"), 401
    return None


@app.after_request
def add_cache_headers(response):
    if request.method == "GET" and request.path.startswith("/v1/"):
        response.headers["Cache-Control"] = f"max-age={config.CACHE_TTL_SECONDS}"
    return response


@app.get("/healthz")
def healthz():
    return jsonify(status="ok")


@app.get("/v1/accounts/<int:account_id>")
def account(account_id):
    acct = accounts.get_account(account_id)
    if acct is None:
        return jsonify(error="not found"), 404
    webhooks.notify_webhook({"type": "account.viewed", "id": acct["id"]})
    return jsonify(id=acct["id"], display_name=acct["name"], plan=acct["plan_code"])


@app.get("/v1/billing/preview")
def billing_preview():
    return jsonify(lines=[], total_cents=0)


if flags.is_enabled("new_billing"):

    @app.get("/v1/billing/invoices")
    def invoices():
        return jsonify(invoices=[])


if flags.is_enabled("exports_v2"):

    @app.get("/v1/exports")
    def exports():
        return jsonify(exports=[])
