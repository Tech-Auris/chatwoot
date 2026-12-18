require 'rails_helper'

RSpec.describe Sales::CommercialOfferPricing do
  let(:account) { create(:account) }
  let(:quote) { create(:sales_quote, account: account) }
  let!(:subscription) do
    create(:account_subscription, account: account, sales_quote: quote, billing_cycle: 'semiannual', payment_method: 'pix',
                                  cycle_started_on: Date.new(2026, 9, 15))
  end
  let(:catalog) { instance_double(Billing::UpgradeCatalog) }
  let(:client) { instance_double(Integrations::Stripe::Client) }
  let(:channel) do
    { stripe_product_id: 'prod_channel', stripe_price_id: 'price_channel_6m', name: 'Canal extra', kind: 'recurring', unit_amount: 60_000 }
  end
  let(:setup) do
    { stripe_product_id: 'prod_setup', stripe_price_id: 'price_setup', name: 'Implantação Guiada', kind: 'one_off', unit_amount: 120_000 }
  end
  let(:recurring_price) { Struct.new(:interval, :interval_count) }
  let(:price) { Struct.new(:active, :recurring, :unit_amount, :tiers, keyword_init: true) }

  before do
    travel_to Date.new(2026, 12, 10)
    allow(catalog).to receive(:find) { |id| [channel, setup].find { |item| item[:stripe_price_id] == id } }
    subscription.items.create!(name: 'Plano Auris', kind: 'plan', quantity: 1, unit_amount: 300_000, stripe_product_id: 'prod_plan')
    annual = ->(amount) { Struct.new(:data).new([price.new(active: true, recurring: recurring_price.new('year', 1), unit_amount: amount)]) }
    allow(client).to receive(:list_prices).with(product_id: 'prod_plan').and_return(annual.call(600_000))
    allow(client).to receive(:list_prices).with(product_id: 'prod_channel').and_return(annual.call(110_000))
  end

  def pricing(**lines)
    described_class.new(account: account, by: 'Gustavo', catalog: catalog, client: client, **lines).perform
  end

  def channel_line(**extra)
    { price_id: 'price_channel_6m', quantity: 1 }.merge(extra)
  end

  it 'prices an add-on up to the renewal exactly like the upgrade of Minha assinatura' do
    upgrade = Billing::UpgradeCheckoutService.new(account: account, kind: 'recurring', catalog: catalog,
                                                  lines: [{ price_id: 'price_channel_6m', quantity: 1 }]).preview

    result = pricing(recurring: [channel_line])

    expect(result[:blocks]['recurring']).to include(amount: upgrade[:amount], pix_amount: upgrade[:pix_amount], months_remaining: 3)
    expect(result).to include(amount: 30_000, pix_amount: 29_250, max_installments: 3)
  end

  it 'charges the adjusted amount but keeps the list price of the add-on' do
    result = pricing(recurring: [channel_line(adjustment: { kind: 'percent', value: 20, reason: 'Fechamento até sexta' })])

    expect(result[:items].first).to include(unit_amount: 60_000, list_amount: 30_000, amount: 24_000,
                                            adjustment: hash_including(kind: 'percent', reason: 'Fechamento até sexta', by: 'Gustavo'))
    expect(result).to include(amount: 24_000, pix_amount: 23_400)
  end

  it 'refuses an adjustment without a reason' do
    expect { pricing(recurring: [channel_line(adjustment: { kind: 'free', reason: ' ' })]) }.to raise_error(described_class::Error, /motivo/)
  end

  it 'takes a courtesy and a free amount' do
    result = pricing(recurring: [channel_line(adjustment: { kind: 'free', reason: 'Parceria' })],
                     one_off: [{ price_id: 'price_setup', quantity: 1, adjustment: { kind: 'custom', value: 90_000, reason: 'Pacote' } }])

    expect(result[:items].pluck(:amount)).to eq([0, 90_000])
    expect(result[:amount]).to eq(90_000)
  end

  it 'never splits the setup into parcels under R$ 500, and takes the fewest parcels of the blocks' do
    expect(pricing(one_off: [{ price_id: 'price_setup', quantity: 1 }])).to include(amount: 120_000, pix_amount: 120_000, max_installments: 2)
    expect(pricing(one_off: [{ price_id: 'price_setup', quantity: 1, adjustment: { kind: 'amount', value: 80_000, reason: 'Bônus' } }]))
      .to include(amount: 40_000, max_installments: 1)

    result = pricing(recurring: [channel_line(quantity: 10)], one_off: [{ price_id: 'price_setup', quantity: 1 }])

    expect(result[:blocks]['recurring'][:max_installments]).to eq(3)
    expect(result[:max_installments]).to eq(2)
  end

  it 'prices the renewal on the new cycle with what the customer holds plus the add-ons of the offer' do
    create(:license_renewal, account: account, sales_quote: quote, due_on: Date.new(2027, 3, 15))

    result = pricing(recurring: [channel_line], renewal: { billing_cycle: 'annual' })

    expect(result[:blocks]['renewal']).to include(amount: 710_000, pix_amount: 639_000, max_installments: 12, billing_cycle: 'annual',
                                                  due_on: '2027-03-15')
    expect(result[:max_installments]).to eq(3)
  end

  it 'refuses add-ons and renewal for the recurring card, which Stripe charges' do
    subscription.update!(payment_method: 'card_recurring')

    expect { pricing(recurring: [channel_line]) }.to raise_error(described_class::Error, /cartão recorrente/)
    expect(pricing(one_off: [{ price_id: 'price_setup', quantity: 1 }])[:amount]).to eq(120_000)
  end

  it 'refuses an empty offer' do
    expect { pricing }.to raise_error(described_class::Error)
  end
end
