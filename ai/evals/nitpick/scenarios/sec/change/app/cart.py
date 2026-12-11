from flask import Blueprint, abort, jsonify, request

bp = Blueprint("cart", __name__)

MAX_QTY = 100

_carts = {}


@bp.post("/cart/items")
def add_item():
    data = request.get_json()
    qty = int(data["qty"])
    _carts.setdefault(data["cart_id"], []).append((data["sku"], qty))
    return jsonify(ok=True)


@bp.post("/cart/gift-cards")
def add_gift_card():
    data = request.get_json()
    qty = int(data["qty"])
    if not 1 <= qty <= MAX_QTY:
        abort(400, "qty must be between 1 and 100")
    _carts.setdefault(data["cart_id"], []).append(("gift-card", qty))
    return jsonify(ok=True)
