require 'rails_helper'

RSpec.describe Sales::RegisterCommercialOfferPaymentService do
  let(:account) { create(:account, stripe_customer_id: 'cus_1') }
  let(:quote) { create(:sales_quote, account: account) }
  let!(:subscription) do
    create(:account_subscription, account: account, sales_quote: quote, billing_cycle: 'semiannual', payment_method: 'pix',
                                  cycle_started_on: Date.new(2026, 9, 15), stripe_subscription_id: 'sub_1')
  end
  let(:offer) { create(:commercial_offer, account: account) }
  let(:stripe) { instance_double(Integrations::Stripe::Client) }
  let(:stripe_subscription) do
    { 'id' => 'sub_1', 'schedule' => nil,
      'items' => { 'data' => [{ 'price' => { 'recurring' => { 'interval' => 'month', 'interval_count' => 6 } } }] } }
  end

  before do
    travel_to Date.new(2026, 12, 10)
    allow(stripe).to receive_messages(create_invoice: Struct.new(:id).new('in_1'), list_products: Struct.new(:data).new([]),
                                      retrieve_subscription: stripe_subscription)
    allow(stripe).to receive(:pay_invoice_out_of_band)
    allow(stripe).to receive(:create_subscription_item)
    allow(stripe).to receive(:update_subscription)
  end

  def register(paid_via: 'inter')
    described_class.new(offer: offer, paid_via: paid_via, client: stripe).perform
  end

  it 'releases the add-on at list price while the link charged the discounted amount' do
    register

    order = offer.upgrade_orders.sole
    expect(order).to have_attributes(kind: 'recurring', status: 'paid', charge_amount: 23_400, amount: 24_000, payment_method: 'pix')
    expect(order.items.first['unit_amount']).to eq(60_000)
    expect(stripe).to have_received(:create_invoice).with(hash_including(items: [hash_including(unit_amount: 23_400)]))
    expect(stripe).to have_received(:create_subscription_item).with(hash_including(
                                                                      subscription_id: 'sub_1', proration_behavior: 'none',
                                                                      price_data: hash_including(unit_amount: 60_000)
                                                                    ))
    expect(subscription.items.find_by(stripe_product_id: 'prod_channel')).to have_attributes(quantity: 1, unit_amount: 60_000)
    expect(offer.reload).to have_attributes(status: 'paid', paid_via: 'inter')
    expect(account.billing_events.where(event: 'offer_paid').count).to eq(1)
  end

  it 'charges the card amount when AsaaS confirms it' do
    offer.update!(payment_method: 'card', installments: 3)

    register(paid_via: 'asaas')

    expect(offer.upgrade_orders.sole).to have_attributes(charge_amount: 24_000, payment_method: 'card', installments: 3)
  end

  it 'releases nothing twice for a repeated webhook' do
    register
    register

    expect(offer.upgrade_orders.count).to eq(1)
    expect(stripe).to have_received(:create_invoice).once
    expect(subscription.items.find_by(stripe_product_id: 'prod_channel').quantity).to eq(1)
  end

  context 'with the renewal on another cycle' do
    let(:renewal_item) do
      { 'kind' => 'renewal', 'name' => 'Renovação Anual a partir de 15/03/2027', 'quantity' => 1, 'unit_amount' => 710_000,
        'list_amount' => 710_000, 'amount' => 700_000, 'billing_cycle' => 'annual',
        'adjustment' => { 'kind' => 'custom', 'value' => 700_000, 'reason' => 'Fidelidade', 'by' => 'Gustavo' } }
    end

    before do
      offer.update!(items: [renewal_item], amount: 700_000, pix_amount: 630_000,
                    blocks: { 'renewal' => { 'amount' => 700_000, 'pix_amount' => 630_000, 'max_installments' => 12,
                                             'billing_cycle' => 'annual', 'due_on' => '2027-03-15' } })
    end

    it 'pays the open period now on the new cycle and opens the next one from its due date' do
      period = create(:license_renewal, account: account, sales_quote: quote, due_on: Date.new(2027, 3, 15))

      register

      expect(period.reload).to have_attributes(status: 'paid', billing_cycle: 'annual', amount: 700_000, payment_method: 'pix',
                                               amount_override: 700_000, override_reason: "Oferta comercial ##{offer.id}")
      expect(stripe).to have_received(:create_invoice).with(hash_including(items: [hash_including(unit_amount: 630_000)]))
      next_period = LicenseRenewal.status_pending.sole
      expect(next_period).to have_attributes(due_on: Date.new(2028, 3, 15), billing_cycle: 'annual')
      expect(subscription.reload.billing_cycle).to eq('semiannual')
      expect(stripe).not_to have_received(:update_subscription)
    end

    it 'ends the monthly Stripe subscription on the renewal date so the month and the year are not charged together' do
      subscription.update!(billing_cycle: 'monthly', payment_method: 'card', cycle_started_on: Date.new(2026, 11, 15))
      offer.update!(blocks: offer.blocks.deep_merge('renewal' => { 'due_on' => '2026-12-15' }))

      register(paid_via: 'asaas')

      cancel_at = Time.find_zone('America/Sao_Paulo').local(2026, 12, 15).to_i
      expect(stripe).to have_received(:update_subscription).with('sub_1', { cancel_at: cancel_at, proration_behavior: 'none' })
      expect(LicenseRenewal.status_paid.sole).to have_attributes(due_on: Date.new(2026, 12, 15), billing_cycle: 'annual')
      expect(LicenseRenewal.status_pending.sole.due_on).to eq(Date.new(2027, 12, 15))
    end
  end

  it 'records nothing in Stripe for a courtesy of everything' do
    offer.update!(items: offer.items.map { |item| item.merge('amount' => 0) }, amount: 0, pix_amount: 0,
                  blocks: { 'recurring' => { 'amount' => 0, 'pix_amount' => 0, 'max_installments' => 3, 'months_remaining' => 3 } })

    register(paid_via: 'courtesy')

    expect(stripe).not_to have_received(:create_invoice)
    expect(subscription.items.find_by(stripe_product_id: 'prod_channel').unit_amount).to eq(60_000)
    expect(offer.reload).to be_status_paid
  end
end
