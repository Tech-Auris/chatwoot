require 'rails_helper'

RSpec.describe Quotes::CalculatorService do
  let(:items) { [{ quantity: 2, unit_amount_cents: 15_000 }, { quantity: 1, unit_amount_cents: 10_001 }] }

  it 'adds the items and takes a fixed discount' do
    result = described_class.new(items: items, discount_kind: 'amount', discount_cents: 1_001).perform

    expect(result.to_h.slice(:subtotal_cents, :discount_cents,
                             :total_cents)).to eq(subtotal_cents: 40_001, discount_cents: 1_001, total_cents: 39_000)
  end

  it 'rounds a percentage discount to the cent' do
    result = described_class.new(items: items, discount_kind: 'percent', discount_percent: 12.5).perform

    expect(result.discount_cents).to eq(5_000)
    expect(result.total_cents).to eq(35_001)
  end

  it 'never takes more than the subtotal' do
    result = described_class.new(items: items, discount_kind: 'amount', discount_cents: 99_999_999).perform

    expect(result.total_cents).to eq(0)
  end

  it 'puts the leftover cents on the first installment so they add up to the total' do
    result = described_class.new(items: [{ quantity: 1, unit_amount_cents: 10_000 }], installments_count: 3).perform

    expect(result.installments).to eq([3_334, 3_333, 3_333])
    expect(result.installments.sum).to eq(result.total_cents)
  end
end
