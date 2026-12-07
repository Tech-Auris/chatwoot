require 'rails_helper'

RSpec.describe Billing::UpgradeCalculator do
  let(:professional) { [{ unit_amount: 108_000, quantity: 1 }] }

  describe '.months_remaining' do
    it 'counts from the hiring to the renewal, rounded to the nearest month' do
      expect(described_class.months_remaining(from: Date.new(2026, 12, 10), to: Date.new(2027, 11, 15))).to eq(11)
      expect(described_class.months_remaining(from: Date.new(2026, 12, 1), to: Date.new(2027, 11, 15))).to eq(11)
      expect(described_class.months_remaining(from: Date.new(2026, 11, 30), to: Date.new(2027, 11, 15))).to eq(12)
    end

    it 'charges at least one month' do
      expect(described_class.months_remaining(from: Date.new(2027, 11, 10), to: Date.new(2027, 11, 15))).to eq(1)
    end
  end

  describe '.recurring' do
    it 'prices the annual mockup example: 11 months of a R$ 1.080/year add-on' do
      result = described_class.recurring(lines: professional, billing_cycle: 'annual', months: 11)

      expect(result).to include(amount: 99_000, pix_amount: 89_925, pix_discount_percent: 9.17, max_installments: 11)
    end

    it 'gives 5% on PIX with 6 months left of an annual plan' do
      result = described_class.recurring(lines: professional, billing_cycle: 'annual', months: 6)

      expect(result).to include(amount: 54_000, pix_amount: 51_300, pix_discount_percent: 5.0, max_installments: 6)
    end

    it 'gives 2,5% on PIX with 3 months left of an annual plan' do
      result = described_class.recurring(lines: professional, billing_cycle: 'annual', months: 3)

      expect(result).to include(amount: 27_000, pix_amount: 26_325, pix_discount_percent: 2.5, max_installments: 3)
    end

    it 'uses the semiannual price and 5% × months ÷ 6 in the third month' do
      result = described_class.recurring(lines: [{ unit_amount: 60_000, quantity: 2 }], billing_cycle: 'semiannual', months: 3)

      expect(result).to include(amount: 60_000, pix_amount: 58_500, pix_discount_percent: 2.5, max_installments: 3)
    end
  end

  describe '.one_off' do
    it 'splits R$ 1.200 in up to 2 parcels of at least R$ 500, with no PIX discount' do
      expect(described_class.one_off(lines: [{ unit_amount: 120_000, quantity: 1 }]))
        .to include(amount: 120_000, pix_amount: 120_000, max_installments: 2)
    end

    it 'charges R$ 400 in a single payment' do
      expect(described_class.one_off(lines: [{ unit_amount: 40_000, quantity: 1 }])).to include(max_installments: 1)
    end

    it 'never goes past 12 parcels' do
      expect(described_class.one_off(lines: [{ unit_amount: 1_000_000, quantity: 1 }])).to include(max_installments: 12)
    end
  end
end
