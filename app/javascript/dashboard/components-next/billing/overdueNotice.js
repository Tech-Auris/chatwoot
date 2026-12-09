// The delinquency ladder of an account (billing_overdue_since, suspension_on
// and billing_invoice_url, from the account or the profile's account list).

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

export const daysUntilSuspension = (account, today = startOfToday()) =>
  Math.round((parseDate(account.suspension_on) - today) / 86400000);

// dd/mm, as in the e-mails and WhatsApp notices.
export const suspensionDateLabel = account => {
  const [, month, day] = account.suspension_on.split('-');
  return `${day}/${month}`;
};
