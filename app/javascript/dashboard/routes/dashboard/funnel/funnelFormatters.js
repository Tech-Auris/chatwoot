const LANG_TO_CURRENCY = {
  pt: 'BRL',
  es: 'EUR',
};

const resolveCurrency = locale => {
  const lang = (locale || 'en').toLowerCase().split(/[-_]/)[0];
  return LANG_TO_CURRENCY[lang] || 'USD';
};

// Column total from the API (`amount_cents`, the sum of the cards' values when
// the account calculates revenue) in front of the count; just the count when
// the stage has no value.
export const stageSummaryLabel = (stage, countLabel, locale) => {
  if (stage.amount_cents === null || stage.amount_cents === undefined)
    return countLabel;
  // eslint-disable-next-line no-use-before-define
  return `${formatCurrency(stage.amount_cents / 100, locale)} · ${countLabel}`;
};

export const formatCurrency = (value, locale) => {
  const num = Number(value);
  if (!Number.isFinite(num)) return '';

  const normalizedLocale = (locale || 'en').replace('_', '-');
  return new Intl.NumberFormat(normalizedLocale, {
    style: 'currency',
    currency: resolveCurrency(locale),
  }).format(num);
};
