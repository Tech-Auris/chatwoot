import { stageSummaryLabel } from '../funnelFormatters';

describe('stageSummaryLabel', () => {
  it('puts the column total in front of the count', () => {
    expect(
      stageSummaryLabel({ amount_cents: 150000 }, '2 conversas', 'pt_BR')
    ).toMatch(/^R\$\s1\.500,00 · 2 conversas$/);
  });

  it('shows only the count when the stage has no value', () => {
    expect(
      stageSummaryLabel({ amount_cents: null }, '2 conversas', 'pt_BR')
    ).toBe('2 conversas');
    expect(stageSummaryLabel({}, '2 conversas', 'pt_BR')).toBe('2 conversas');
  });
});
