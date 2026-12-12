require 'rails_helper'

RSpec.describe Billing::RenewalPricing do
  let(:client) { instance_double(Integrations::Stripe::Client) }
  let(:account) { create(:account) }
  let(:subscription) { create(:account_subscription, account: account, billing_cycle: 'annual', payment_method: 'pix') }
  let(:renewal) { create(:license_renewal, account: account, sales_quote: nil, amount: 1) }
  let(:recurring) { Struct.new(:interval, :interval_count) }
  let(:price) { Struct.new(:active, :recurring, :unit_amount, :tiers, :tiers_mode, keyword_init: true) }

  before do
    subscription.items.create!(name: 'Plano Auris', kind: 'plan', quantity: 1, unit_amount: 500_000, stripe_product_id: 'prod_plan')
    subscription.items.create!(name: 'Profissional adicional', kind: 'addon', quantity: 2, unit_amount: 80_000, stripe_product_id: 'prod_prof')
    plan_prices = [price.new(active: true, recurring: recurring.new('month', 1), unit_amount: 59_900),
                   price.new(active: true, recurring: recurring.new('year', 1), unit_amount: 600_000)]
    allow(client).to receive(:list_prices).with(product_id: 'prod_plan').and_return(Struct.new(:data).new(plan_prices))
    allow(client).to receive(:list_prices).with(product_id: 'prod_prof').and_return(Struct.new(:data).new([]))
  end

  def pricing
    described_class.new(renewal, client: client)
  end

  it 'prices what the customer holds at the list price of the cycle in force' do
    expect(pricing.lines.map(&:amount)).to eq([600_000, 160_000])
    expect(pricing.total).to eq(760_000)
  end

  it 'gives the PIX discount of the sale and splits the card over the months of the cycle' do
    expect(pricing.pix_discount_percent).to eq(10)
    expect(pricing.pix_amount).to eq(684_000)
    expect(pricing.installments).to eq(12)
    expect(pricing.installment_amount).to eq(63_333)
  end

  it 'gives 5% on PIX on the semiannual plan' do
    subscription.update!(billing_cycle: 'semiannual')
    allow(client).to receive(:list_prices).with(product_id: 'prod_plan').and_return(Struct.new(:data).new([]))

    expect(pricing.pix_discount_percent).to eq(5)
    expect(pricing.installments).to eq(6)
  end

  it 'uses the amount the consultant negotiated' do
    renewal.update!(amount_override: 500_000)

    expect(pricing.total).to eq(500_000)
    expect(pricing.pix_amount).to eq(450_000)
  end

  it 'keeps the amount frozen once the customer picked how to pay' do
    renewal.update!(payment_method: 'card', amount: 700_000)

    expect(pricing.total).to eq(700_000)
  end
end
