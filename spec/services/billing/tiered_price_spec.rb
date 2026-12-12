require 'rails_helper'

RSpec.describe Billing::TieredPrice do
  let(:tiers) do
    [{ up_to: 8, unit_amount: 5900, flat_amount: 0 }, { up_to: 29, unit_amount: 2900, flat_amount: 0 },
     { up_to: 59, unit_amount: 1900, flat_amount: 0 }, { up_to: nil, unit_amount: 900, flat_amount: 0 }]
  end

  describe '.total' do
    it 'charges each band at its own price when graduated' do
      expect(described_class.total(tiers: tiers, mode: 'graduated', quantity: 10)).to eq((8 * 5900) + (2 * 2900))
    end

    it 'charges the whole quantity at the band it falls in when by volume' do
      expect(described_class.total(tiers: tiers, mode: 'volume', quantity: 10)).to eq(10 * 2900)
    end

    it 'adds the flat amount of each band reached' do
      flat = [{ up_to: 2, unit_amount: 100, flat_amount: 1000 }, { up_to: nil, unit_amount: 50, flat_amount: 500 }]

      expect(described_class.total(tiers: flat, mode: 'graduated', quantity: 3)).to eq(200 + 1000 + 50 + 500)
    end
  end

  describe '.unit_amount' do
    it 'prices a first unit at the first band' do
      expect(described_class.unit_amount(tiers: tiers, mode: 'graduated', held: 0, quantity: 1)).to eq(5900)
    end

    it 'prices the units after the ones already held' do
      expect(described_class.unit_amount(tiers: tiers, mode: 'graduated', held: 8, quantity: 1)).to eq(2900)
    end

    it 'averages units that cross a band' do
      expect(described_class.unit_amount(tiers: tiers, mode: 'graduated', held: 7, quantity: 2)).to eq((5900 + 2900) / 2)
    end
  end
end
