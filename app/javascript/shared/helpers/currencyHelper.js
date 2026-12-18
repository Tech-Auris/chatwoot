// Money is kept in integer cents (`*_cents`) and shown in reais (R$ 1.234,56).
const BRL = new Intl.NumberFormat('pt-BR', {
  style: 'currency',
  currency: 'BRL',
});

export const formatCents = cents => BRL.format((cents || 0) / 100);

// "1.234,56", "1234.56" or "1234" typed in a field → 123456.
export const parseReaisToCents = value => {
  const text = String(value ?? '').trim();
  if (!text) return 0;
  const normalized = text.includes(',')
    ? text.replace(/\./g, '').replace(',', '.')
    : text;
  const number = Number(normalized.replace(/[^\d.-]/g, ''));
  return Number.isFinite(number) ? Math.round(number * 100) : 0;
};
