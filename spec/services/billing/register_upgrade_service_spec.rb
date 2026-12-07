require 'rails_helper'

RSpec.describe Billing::RegisterUpgradeService do
  let(:account) { create(:account, stripe_customer_id: 'cus_1') }
  let(:quote) { create(:sales_quote, account: account) }
  let!(:subscription) do
    create(:account_subscription, account: account, sales_quote: quote, billing_cycle: 'annual', payment_method: 'pix',
                                  cycle_started_on: Date.new(2026, 11, 15))
  end
  let(:order) { create(:upgrade_order, account: account) }
  let(:stripe) { instance_double(Integrations::Stripe::Client) }

  before do
    allow(stripe).to receive_messages(create_invoice: Struct.new(:id).new('in_up'), list_subscriptions: [],
                                      list_products: Struct.new(:data).new([]))
    allow(stripe).to receive(:pay_invoice_out_of_band)
    allow(stripe).to receive(:create_subscription_item)
  end

  def register(paid_via: 'inter')
    described_class.new(order: order, paid_via: paid_via, client: stripe).perform
  end

  it 'releases the add-on, records it in Stripe as paid out of band and opens the ClickUp task' do
    expect { register }.to have_enqueued_job(Billing::UpgradeClickupTaskJob).with(order.id)

    expect(order.reload).to have_attributes(status: 'paid', stripe_invoice_id: 'in_up')
    expect(stripe).to have_received(:create_invoice).with(hash_including(customer_id: 'cus_1',
                                                                         items: [hash_including(unit_amount: 89_925)]))
    expect(stripe).to have_received(:pay_invoice_out_of_band).with('in_up', paid_via: 'inter')
    expect(subscription.items.find_by(stripe_product_id: 'prod_prof').quantity).to eq(1)
  end

  it 'adds the add-on to an existing Stripe subscription without a new charge' do
    subscription.update!(stripe_subscription_id: 'sub_1')
    allow(stripe).to receive(:retrieve_subscription)
      .and_return({ 'id' => 'sub_1', 'schedule' => nil,
                    'items' => { 'data' => [{ 'price' => { 'recurring' => { 'interval' => 'year', 'interval_count' => 1 } } }] } })

    register(paid_via: 'asaas')

    expect(stripe).to have_received(:create_subscription_item).with(
      subscription_id: 'sub_1', quantity: 1, proration_behavior: 'none',
      price_data: { currency: 'brl', product: 'prod_prof', unit_amount: 108_000, recurring: { interval: 'year', interval_count: 1 } }
    )
  end

  it 'adds the add-on to every remaining phase of the recurring card schedule' do
    subscription.update!(payment_method: 'card_recurring', stripe_subscription_id: 'sub_1')
    now = Time.current.to_i
    allow(stripe).to receive(:retrieve_subscription)
      .and_return({ 'id' => 'sub_1', 'schedule' => 'sub_sched_1',
                    'items' => { 'data' => [{ 'price' => { 'recurring' => { 'interval' => 'month', 'interval_count' => 1 } } }] } })
    allow(stripe).to receive(:retrieve_subscription_schedule).and_return(
      { 'phases' => [
        { 'items' => [{ 'price' => 'price_first', 'quantity' => 1 }], 'start_date' => now - 100, 'end_date' => now + 100 },
        { 'items' => [{ 'price' => 'price_renewal', 'quantity' => 1 }], 'start_date' => now + 100, 'end_date' => now + 200 }
      ] }
    )
    allow(stripe).to receive(:update_subscription_schedule)

    register(paid_via: 'stripe')

    expect(stripe).to have_received(:update_subscription_schedule) do |_id, attributes|
      expect(attributes[:phases].map { |phase| phase[:items].size }).to eq([2, 2])
      expect(attributes[:phases][1][:items].last).to include(price_data: hash_including(unit_amount: 9_000), quantity: 1)
    end
    expect(stripe).not_to have_received(:create_invoice)
  end

  it 'does nothing twice for a repeated webhook' do
    register
    register

    expect(stripe).to have_received(:create_invoice).once
    expect(subscription.items.find_by(stripe_product_id: 'prod_prof').quantity).to eq(1)
  end

  it 'puts the add-on in the pending PIX renewal, at its PIX price' do
    renewal = create(:pix_renewal, account: account, sales_quote: quote, amount: 900_000, due_on: Date.new(2027, 11, 15))

    register

    expect(renewal.reload.amount).to eq(900_000 + 97_200)
  end

  it 'raises the inbox limit for a channel add-on' do
    account.update!(limits: { 'inboxes' => 2 })
    product = Struct.new(:id, :metadata).new('prod_prof', { 'auris_limit' => 'inboxes' })
    allow(stripe).to receive(:list_products).and_return(Struct.new(:data).new([product]))

    register

    expect(account.reload.limits['inboxes']).to eq(3)
  end
end
