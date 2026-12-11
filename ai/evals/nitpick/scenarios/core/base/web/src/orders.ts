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
