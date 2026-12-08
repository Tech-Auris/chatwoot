require 'rails_helper'

RSpec.describe PriceAdjustment do
  let(:attributes) { { stripe_product_id: 'prod_plan', old_unit_amount: 50_000, new_unit_amount: 55_000 } }

  before { travel_to(Time.zone.parse('2026-12-07 12:00 -03:00')) }

  it 'accepts a date exactly 30 days ahead and e-mails on the day it is scheduled' do
    adjustment = described_class.create!(attributes.merge(effective_on: Date.new(2027, 1, 6)))

    expect(adjustment.notify_on).to eq(Date.new(2026, 12, 7))
  end

  it 'refuses a date less than 30 days ahead' do
    adjustment = described_class.new(attributes.merge(effective_on: Date.new(2027, 1, 5)))

    expect(adjustment).not_to be_valid
    expect(adjustment.errors[:effective_on].join).to include('06/01/2027')
  end

  it 'counts the days in São Paulo, not in UTC' do
    travel_to(Time.zone.parse('2026-12-07 22:30 -03:00'))

    expect(described_class.earliest_effective_on).to eq(Date.new(2027, 1, 6))
  end

  describe '#first_invoice_on' do
    let(:adjustment) { described_class.new(effective_on: Date.new(2027, 2, 10)) }

    it 'is the first billing day on or after the date' do
      expect(adjustment.first_invoice_on(10)).to eq(Date.new(2027, 2, 10))
      expect(adjustment.first_invoice_on(15)).to eq(Date.new(2027, 2, 15))
      expect(adjustment.first_invoice_on(5)).to eq(Date.new(2027, 3, 5))
    end

    it 'falls on the last day of a shorter month' do
      expect(described_class.new(effective_on: Date.new(2027, 2, 1)).first_invoice_on(31)).to eq(Date.new(2027, 2, 28))
    end
  end
end
