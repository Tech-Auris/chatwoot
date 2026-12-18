import { format, parseISO } from 'date-fns';

// Financeiro › Contas a receber: the statuses shown ("overdue" is computed by the
// server from the due date), the payment methods and the card brands.
export const STATUS_CLASSES = {
  open: 'bg-n-slate-3 text-n-slate-11',
  partially_paid: 'bg-n-amber-3 text-n-amber-11',
  paid: 'bg-n-teal-3 text-n-teal-11',
  overdue: 'bg-n-ruby-3 text-n-ruby-11',
  canceled: 'bg-n-slate-3 text-n-slate-10 line-through',
};

export const STATUSES = Object.keys(STATUS_CLASSES);

// Offered besides the unit's private payment methods.
export const INTERNAL_METHODS = ['transfer', 'insurance'];
export const CARD_METHODS = ['card', 'card_installments'];
export const CARD_BRANDS = [
  'visa',
  'mastercard',
  'elo',
  'amex',
  'hipercard',
  'other',
];

export const formatDay = iso => format(parseISO(iso), 'dd/MM');
export const formatDate = iso => format(parseISO(iso), 'dd/MM/yyyy');

// The source column: the appointment or proposal, the insurer's monthly batch, or manual.
export const sourceText = (t, invoice) => {
  if (invoice.source_type)
    return t(`FINANCIAL.SOURCE.${invoice.source_type}`, {
      label: invoice.source_label || '',
    });
  if (invoice.payer_kind === 'insurer')
    return t('FINANCIAL.SOURCE.INSURER_BATCH', { count: invoice.items_count });
  return t('FINANCIAL.SOURCE.MANUAL');
};
