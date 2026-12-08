import {
  formatDate,
  formatMoney,
  formatPeriod,
  localToday,
  orderLines,
} from '../helpers';

describe('subscription helpers', () => {
  it('formats cents as reais', () => {
    expect(formatMoney(89925).replace(/\s/g, ' ')).toBe('R$ 899,25');
  });

  it('formats an ISO date without shifting the day', () => {
    expect(formatDate('2027-11-15')).toBe('15/11/2027');
  });

  it('formats a token period', () => {
    expect(formatPeriod('2026-11')).toBe('11/2026');
  });

  it('builds the order lines from the chosen quantities', () => {
    expect(orderLines({ price_a: 1, price_b: 0, price_c: 2 })).toEqual([
      { price_id: 'price_a', quantity: 1 },
      { price_id: 'price_c', quantity: 2 },
    ]);
  });
});

describe('localToday', () => {
  it('uses the local calendar day', () => {
    expect(localToday(new Date(2026, 11, 10, 23, 30))).toBe('2026-12-10');
  });
});
