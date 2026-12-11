export interface Logger {
  info(fields: Record<string, string>, message: string): void;
}

export interface OrderPaid {
  orderId: string;
}

export function onOrderPaid(event: OrderPaid, log: Logger): void {
  log.info({ orderId: event.orderId }, 'order paid');
}
