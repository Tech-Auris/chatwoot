import { calculateProposal } from './proposalMath';

describe('calculateProposal', () => {
  const items = [
    { quantity: 2, unit_amount_cents: 15000 },
    { quantity: 1, unit_amount_cents: 10001 },
  ];

  it('takes a fixed discount, never past the subtotal', () => {
    expect(
      calculateProposal({ items, discountKind: 'amount', discountCents: 1001 })
        .total
    ).toBe(39000);
    expect(
      calculateProposal({ items, discountKind: 'amount', discountCents: 1e9 })
        .total
    ).toBe(0);
  });

  it('rounds a percentage discount to the cent', () => {
    const result = calculateProposal({
      items,
      discountKind: 'percent',
      discountPercent: 12.5,
    });
    expect(result.discount).toBe(5000);
    expect(result.total).toBe(35001);
  });

  it('puts the leftover cents on the first installment', () => {
    const result = calculateProposal({
      items: [{ quantity: 1, unit_amount_cents: 10000 }],
      installmentsCount: 3,
    });
    expect(result.installments).toEqual([3334, 3333, 3333]);
  });
});
