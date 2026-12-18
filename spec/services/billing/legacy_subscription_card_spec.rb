require 'rails_helper'

RSpec.describe Billing::LegacySubscriptionCard do
  include LegacyMonthlyStripeHelpers

  let(:account) { create(:account, stripe_customer_id: 'cus_1', token_payment_method: :card, token_payment_method_id: 'pm_tokens') }
  let(:client) { instance_double(Integrations::Stripe::Client) }
  let(:card) { described_class.new(account: account, client: client) }
  let(:invoices) { [subscription_invoice] }

  def save!(setup = 'seti_1')
    described_class.new(account: account.reload, client: client).save!(subscription_id: 'sub_1', setup_intent_id: setup)
  end

  def charged(status)
    allow(client).to receive(:charge_invoice) do |id, **|
      invoices.clear if status == 'paid'
      subscription_invoice(id: id, status: status)
    end
  end

  before do
    allow(Integrations::Stripe::Client).to receive(:new).and_return(client)
    allow(client).to receive(:list_subscriptions).with(customer_id: 'cus_1').and_return([monthly_subscription])
    allow(client).to receive(:open_invoices).with(subscription_id: 'sub_1') { invoices.dup }
    allow(client).to receive(:retrieve_setup_intent) { |id| Stripe::SetupIntent.construct_from(id: id, payment_method: 'pm_new') }
    allow(client).to receive(:charge_subscription_on_card)
    Billing::DelinquencyLadder.new(account).start!(invoice: subscription_invoice, track: 'legacy_monthly')
  end

  it 'moves the subscription to the card, charges what is open and brings the account back' do
    charged('paid')

    save!

    expect(client).to have_received(:charge_subscription_on_card).with('sub_1', payment_method_id: 'pm_new')
    expect(client).to have_received(:charge_invoice).with('in_1', payment_method_id: 'pm_new').once
    expect(account.reload).to have_attributes(billing_overdue_since: nil, token_payment_method_id: 'pm_tokens')
  end

  it 'charges once when Stripe repeats the event, even after a declined card' do
    charged('open')

    2.times { save! }

    expect(client).to have_received(:charge_invoice).once
    expect(account.reload).to be_billing_overdue
    expect(card.last_charge).to eq(:declined)

    save!('seti_2')
    expect(client).to have_received(:charge_invoice).twice
  end

  describe '#offered?' do
    it 'is for who pays by invoice and has not registered a card yet' do
      expect(card).to be_offered

      charged('open')
      save!
      expect(card).not_to be_offered
    end

    it 'is not for who already pays by card, nor for the other track' do
      paying_by_card = create(:account)
      Billing::DelinquencyLadder.new(paying_by_card).start!(invoice: card_invoice, track: 'legacy_monthly')
      new_customer = create(:account)
      Billing::DelinquencyLadder.new(new_customer).start!(invoice: subscription_invoice)

      expect(described_class.new(account: paying_by_card)).not_to be_offered
      expect(described_class.new(account: new_customer)).not_to be_offered
    end
  end
end
