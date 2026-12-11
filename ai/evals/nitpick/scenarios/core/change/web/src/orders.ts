import { Db } from "./db";

export interface OrderItem {
  sku: string;
  qty: number;
}

export interface NewOrder {
  id: number;
  customerId: number;
  totalCents: number;
  items: OrderItem[];
}

export function totalQty(items: OrderItem[]): number {
  return items.reduce((sum, item) => sum + item.qty, 0);
}

export function saveOrder(db: Db, order: NewOrder): void {
  db.run("INSERT INTO orders (id, customer_id, total_cents) VALUES (?, ?, ?)", [
    order.id,
    order.customerId,
    order.totalCents,
  ]);
  for (const item of order.items) {
    db.run("INSERT INTO order_items (order_id, sku, qty) VALUES (?, ?, ?)", [
      order.id,
      item.sku,
      item.qty,
    ]);
  }
}

export function cancelOrder(db: Db, orderId: number): void {
  db.transaction(() => {
    db.run("UPDATE orders SET status = ? WHERE id = ?", ["cancelled", orderId]);
    db.run("DELETE FROM order_items WHERE order_id = ?", [orderId]);
  })();
}
