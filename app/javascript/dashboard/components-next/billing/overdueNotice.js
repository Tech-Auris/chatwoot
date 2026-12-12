// The billing warnings of an account, for the bar on top of the platform:
// - the delinquency ladder of the license (billing_overdue_since,
//   suspension_on and billing_invoice_url, from the account or the profile's
//   account list);
// - the postpaid tokens (token_overdue, token_payment_missing_ai_off_on and
//   billing_ai_hold_reasons, from the account);
// - the license renewal (license_renewal: due_on, url and phase — upcoming
//   from 15 to 6 days before, soon from 5 to 1, expired from the due date).

const parseDate = value => {
  const [year, month, day] = value.split('-').map(Number);
  return new Date(year, month - 1, day);
};

const startOfToday = () => {
  const now = new Date();
  return new Date(now.getFullYear(), now.getMonth(), now.getDate());
};

export const isBillingOverdue = account =>
  Boolean(account?.billing_overdue_since && account?.suspension_on);

export const daysUntil = (isoDate, today = startOfToday()) =>
  Math.round((parseDate(isoDate) - today) / 86400000);

export const daysUntilSuspension = (account, today = startOfToday()) =>
  daysUntil(account.suspension_on, today);

export const renewalPhase = account => account?.license_renewal?.phase || null;

// '2026-12-11' → '11/12', as in the e-mails and WhatsApp notices.
export const dayMonth = isoDate => {
  const [, month, day] = isoDate.split('-');
  return `${day}/${month}`;
};

export const suspensionDateLabel = account => dayMonth(account.suspension_on);

// The day before, as an ISO date ('2026-12-11' → '2026-12-10').
export const dayBefore = isoDate => {
  const date = parseDate(isoDate);
  date.setDate(date.getDate() - 1);
  const pad = value => String(value).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
};

// One warning at a time, the most serious: license > renewal > tokens >
// payment method. An expired renewal is the license on the ladder, told as a
// renewal.
export const billingNotice = account => {
  if (account?.status === 'suspended') return null;
  if (renewalPhase(account) === 'expired') return 'renewal_expired';
  if (isBillingOverdue(account)) return 'license';
  if (renewalPhase(account)) return 'renewal';
  if (account?.token_overdue) return 'token_overdue';
  if (account?.billing_ai_hold_reasons?.includes('token_payment_missing')) {
    return 'payment_missing_ai_off';
  }
  if (account?.token_payment_missing_ai_off_on) return 'payment_missing';
  return null;
};
