const currency = new Intl.NumberFormat('pt-BR', {
  style: 'currency',
  currency: 'BRL',
});

// Amounts travel in cents.
export const formatMoney = cents => currency.format((cents || 0) / 100);

// '2027-11-15' → '15/11/2027', without the timezone shifting the day.
export const formatDate = isoDate => {
  if (!isoDate) return '';
  const [year, month, day] = isoDate.slice(0, 10).split('-');
  return `${day}/${month}/${year}`;
};

// Today as 'YYYY-MM-DD' in the browser's own timezone.
export const localToday = (date = new Date()) => {
  const pad = value => String(value).padStart(2, '0');
  return `${date.getFullYear()}-${pad(date.getMonth() + 1)}-${pad(date.getDate())}`;
};

// '2026-11' → '11/2026'
export const formatPeriod = period => {
  const [year, month] = (period || '').split('-');
  return month ? `${month}/${year}` : period;
};

// The lines of an upgrade as the API takes them, leaving out what is at zero.
export const orderLines = quantities =>
  Object.entries(quantities)
    .filter(([, quantity]) => quantity > 0)
    .map(([priceId, quantity]) => ({ price_id: priceId, quantity }));
