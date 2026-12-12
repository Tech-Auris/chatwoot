require 'rails_helper'

RSpec.describe Billing::UpgradeCatalog do
  let(:client) { instance_double(Integrations::Stripe::Client) }
  let(:products) do
    [
      Stripe::Product.construct_from(id: 'prod_channel', name: 'Adicional de Canal', metadata: { auris_self_service: 'true' }),
      Stripe::Product.construct_from(id: 'prod_prof', name: 'Adicional de Profissional', metadata: { auris_self_service: 'true' }),
      Stripe::Product.construct_from(id: 'prod_hidden', name: 'Fora do autoatendimento', metadata: {})
    ]
  end
  let(:prices) do
    [
      Stripe::Price.construct_from(id: 'price_channel', product: 'prod_channel', active: true, billing_scheme: 'per_unit', unit_amount: 6900,
                                   recurring: { interval: 'month', interval_count: 1 }),
      Stripe::Price.construct_from(id: 'price_prof', product: 'prod_prof', active: true, billing_scheme: 'tiered', unit_amount: nil,
                                   tiers_mode: 'graduated', recurring: { interval: 'month', interval_count: 1 },
                                   tiers: [{ up_to: 8, unit_amount: 5900, flat_amount: nil }, { up_to: nil, unit_amount: 2900, flat_amount: nil }]),
      Stripe::Price.construct_from(id: 'price_hidden', product: 'prod_hidden', active: true, billing_scheme: 'per_unit', unit_amount: 100,
                                   recurring: { interval: 'month', interval_count: 1 })
    ]
  end

  before do
    allow(client).to receive(:list_products).with(active: true).and_return(Stripe::ListObject.construct_from(data: products))
    allow(client).to receive(:list_prices).and_return(Stripe::ListObject.construct_from(data: prices))
  end

  it 'offers the self-service products, a price by tiers at what the next unit costs' do
    items = described_class.new(billing_cycle: 'monthly', client: client).items

    expect(items.pluck(:stripe_price_id, :unit_amount)).to eq([['price_channel', 6900], ['price_prof', 5900]])
    expect(items.last).to include(tiers_mode: 'graduated', tiers: [{ up_to: 8, unit_amount: 5900, flat_amount: 0 },
                                                                   { up_to: nil, unit_amount: 2900, flat_amount: 0 }])
  end

  it 'counts the units the customer already holds' do
    item = described_class.new(billing_cycle: 'monthly', held: { 'prod_prof' => 8 }, client: client).find('price_prof')

    expect(item[:unit_amount]).to eq(2900)
  end
end
