import { formatCents, parseReaisToCents } from '../currencyHelper';

describe('currencyHelper', () => {
  it('formats cents as reais', () => {
    expect(formatCents(123456).replace(/\s/g, ' ')).toBe('R$ 1.234,56');
    expect(formatCents(null).replace(/\s/g, ' ')).toBe('R$ 0,00');
  });

  it('parses what the user typed into cents', () => {
    expect(parseReaisToCents('1.234,56')).toBe(123456);
    expect(parseReaisToCents('1234.5')).toBe(123450);
    expect(parseReaisToCents('300')).toBe(30000);
    expect(parseReaisToCents('')).toBe(0);
  });
});
