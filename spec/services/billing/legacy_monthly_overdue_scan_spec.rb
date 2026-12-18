require 'rails_helper'

RSpec.describe Billing::LegacyMonthlyOverdueScan do
  include LegacyMonthlyStripeHelpers

  let!(:account) { create(:account, stripe_customer_id: 'cus_1') }
  let(:client) { instance_double(Integrations::Stripe::Client) }
  let(:subscriptions) { [monthly_subscription] }
  let(:invoices) { [subscription_invoice] }
  let(:scan) { described_class.new(client: client) }

  def turn(value)
    InstallationConfig.find_or_initialize_by(name: described_class::CONFIG_KEY).update!(value: value)
    GlobalConfig.clear_cache
  end

  before do
    allow(Integrations::Stripe::Client).to receive(:new).and_return(client)
    allow(client).to receive(:list_subscriptions) { subscriptions }
    allow(client).to receive(:open_invoices) { invoices }
    allow(client).to receive(:retrieve_invoice).with('in_1').and_return(subscription_invoice)
    turn(true)
  end

  describe 'who is late' do
    def late
      described_class.new(client: client).overdue.map { |entry| [entry.account, entry.invoice.id] }
    end

    it 'finds an invoice past its due date and a declined card, by the oldest' do
      invoices.push(subscription_invoice(id: 'in_old', created: 60.days.ago.to_i))
      expect(late).to eq([[account, 'in_old']])

      invoices.replace([card_invoice])
      expect(late).to eq([[account, 'in_1']])
    end

    # The customer tried a card on the invoice page and it was declined.
    it 'ignores an invoice still within its due date, declined or not' do
      invoices.replace([subscription_invoice(due_date: 2.days.from_now.to_i, attempted: true), card_invoice(attempted: false)])

      expect(late).to be_empty
    end

    it 'ignores one-off and token invoices, which have no subscription' do
      invoices.replace([subscription_invoice(parent: nil)])

      expect(late).to be_empty
    end

    it 'ignores who is not an older monthly customer' do
      create(:account, stripe_customer_id: 'cus_2')
      create(:sales_quote, stripe_subscription_id: 'sub_sold')
      create(:account_subscription, stripe_subscription_id: 'sub_renewed')
      yearly = { data: [{ price: { recurring: { interval: 'year', interval_count: 1 } } }] }
      subscriptions.replace([monthly_subscription(id: 'sub_sold'), monthly_subscription(id: 'sub_renewed'),
                             monthly_subscription(id: 'sub_quote', metadata: { sales_quote_id: '9' }),
                             monthly_subscription(id: 'sub_year', items: yearly), monthly_subscription(id: 'sub_gone', status: 'canceled'),
                             monthly_subscription(id: 'sub_unlinked', customer: 'cus_9')])
      invoices.replace(subscriptions.map { |subscription| subscription_invoice(id: "in_#{subscription.id}", subscription: subscription.id) })

      expect(late).to be_empty
    end
  end

  describe '#perform' do
    it 'puts who is late on day 0 today, however old the debt' do
      invoices.replace([subscription_invoice(due_date: 90.days.ago.to_i)])

      freeze_time do
        expect { scan.perform }.to have_enqueued_job(Billing::OverdueNoticeJob).with(account.id, 'warning', Time.current.iso8601)
        expect(account.reload).to have_attributes(status: 'active', billing_overdue_since: Time.current, billing_ladder_track: 'legacy_monthly')
      end
      expect { described_class.new(client: client).perform }.not_to have_enqueued_job(Billing::OverdueNoticeJob)
    end

    it 'touches nobody with the key off' do
      turn(false)

      expect { scan.perform }.not_to have_enqueued_job(Billing::OverdueNoticeJob)
      expect(account.reload).not_to be_billing_overdue
      expect(scan.overdue.map(&:account)).to eq([account])
    end

    it 'does not warn an account the team suspended' do
      account.suspended!

      scan.perform

      expect(account.reload).not_to be_billing_overdue
    end

    it 'goes on when one account fails' do
      other = create(:account, stripe_customer_id: 'cus_2')
      subscriptions.push(monthly_subscription(id: 'sub_2', customer: 'cus_2'))
      invoices.push(subscription_invoice(id: 'in_2', subscription: 'sub_2'))
      broken = instance_double(Billing::DelinquencyLadder)
      allow(broken).to receive(:start!).and_raise('boom')
      allow(Billing::DelinquencyLadder).to receive(:new).and_call_original
      allow(Billing::DelinquencyLadder).to receive(:new).with(account).and_return(broken)

      scan.perform

      expect(other.reload).to be_billing_overdue
    end

    context 'when the payment webhook was lost' do
      before do
        scan.perform
        invoices.clear
      end

      it 'brings the account back, even with the key off' do
        turn(false)
        allow(client).to receive(:retrieve_invoice).with('in_1').and_return(subscription_invoice(status: 'paid'))

        described_class.new(client: client).perform

        expect(account.reload).to have_attributes(status: 'active', billing_overdue_since: nil)
      end

      # Stripe may write an invoice off by itself after the retries.
      it 'keeps the account on the ladder while the invoice was not paid' do
        allow(client).to receive(:retrieve_invoice).with('in_1').and_return(subscription_invoice(status: 'uncollectible'))

        described_class.new(client: client).perform

        expect(account.reload).to be_billing_overdue
      end
    end
  end
end
