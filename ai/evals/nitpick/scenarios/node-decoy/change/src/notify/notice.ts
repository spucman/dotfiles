export interface Notice {
  id: string;
  title: string;
  body: string | null;
  link: string | null;
  locale: string | null;
}

export function paidNotice(orderId: string): Notice {
  return { id: orderId, title: 'Order paid', body: null, link: null, locale: null };
}
