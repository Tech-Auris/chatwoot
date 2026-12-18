// The editor's preview of a proposal's totals, the same arithmetic as
// Quotes::CalculatorService on the server (which has the final word): the
// discount never goes past the subtotal and the leftover cents of the
// installments go to the first one.
export const calculateProposal = ({
  items,
  discountKind,
  discountPercent,
  discountCents,
  installmentsCount,
}) => {
  const subtotal = items.reduce(
    (sum, item) =>
      sum +
      (Number(item.quantity) || 0) * (Math.round(item.unit_amount_cents) || 0),
    0
  );
  const rawDiscount =
    discountKind === 'percent'
      ? Math.round((subtotal * (Number(discountPercent) || 0)) / 100)
      : Math.max(Math.round(discountCents) || 0, 0);
  const discount = Math.min(rawDiscount, subtotal);
  const total = subtotal - discount;
  const count = Math.max(Number(installmentsCount) || 1, 1);
  const base = Math.floor(total / count);
  const installments = Array.from({ length: count }, (_, index) =>
    index === 0 ? base + (total - base * count) : base
  );
  return { subtotal, discount, total, installments };
};

export const formatCents = cents =>
  new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' }).format(
    (cents || 0) / 100
  );

export const STATUS_CLASSES = {
  draft: 'bg-n-slate-3 text-n-slate-11',
  sent: 'bg-n-blue-3 text-n-blue-11',
  viewed: 'bg-n-iris-3 text-n-iris-11',
  approved: 'bg-n-teal-3 text-n-teal-11',
  rejected: 'bg-n-ruby-3 text-n-ruby-11',
  awaiting_financing: 'bg-n-amber-3 text-n-amber-11',
  executed: 'bg-n-teal-3 text-n-teal-11',
  expired: 'bg-n-slate-3 text-n-slate-11',
};

export const STATUSES = Object.keys(STATUS_CLASSES);
