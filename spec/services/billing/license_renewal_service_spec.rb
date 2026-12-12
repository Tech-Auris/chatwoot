require 'rails_helper'

RSpec.describe Billing::LicenseRenewalService do
  let(:client) { instance_double(Integrations::Stripe::Client) }
  let(:account) { create(:account, stripe_customer_id: 'cus_1') }
  let(:quote) { create(:sales_quote, status: :converted, payment_method: :pix, billing_cycle: :annual, total_amount: 900_000, account: account) }
  let(:renewal) { create(:license_renewal, account: account, sales_quote: quote, due_on: 5.days.from_now.to_date, amount: 900_000) }

  def stripe_invoice(id: 'in_1')
    Struct.new(:id, :hosted_invoice_url).new(id, 'https://invoice.stripe.com/x')
  end

  describe '.open_period' do
    it 'opens the next period a cycle ahead, priced from the subscription' do
      subscription = create(:account_subscription, account: account, billing_cycle: 'semiannual', sales_quote: quote)
      subscription.items.create!(name: 'Plano Auris', quantity: 1, unit_amount: 450_000)

      period = described_class.open_period(account: account, from: Date.new(2027, 1, 10))

      expect(period).to have_attributes(due_on: Date.new(2027, 7, 10), amount: 450_000, sales_quote: quote, status: 'pending')
      expect(period.public_token).to be_present
    end

    it 'follows the cycle of the proposal when the account has no subscription' do
      period = described_class.open_period(account: account, from: Date.new(2027, 1, 10), quote: quote)

      expect(period).to have_attributes(due_on: Date.new(2028, 1, 10), amount: 900_000)
    end
  end

  describe '#issue_invoice!' do
    it 'bills the period at the PIX price and records where the invoice lives' do
      expect(client).to receive(:create_invoice).with(
        hash_including(customer_id: 'cus_1', days_until_due: 5, metadata: { license_renewal_id: renewal.id },
                       items: [hash_including(unit_amount: 810_000)])
      ).and_return(stripe_invoice)

      described_class.new(renewal: renewal, client: client).issue_invoice!

      expect(renewal.reload).to have_attributes(status: 'invoiced', stripe_invoice_id: 'in_1')
    end

    it 'refuses to bill the same period twice' do
      renewal.update!(status: :invoiced)

      expect { described_class.new(renewal: renewal, client: client).issue_invoice! }
        .to raise_error(described_class::InvalidTransition, /já foi faturada/)
    end
  end

  describe '#register_payment!' do
    it 'writes the invoice off and opens the next period' do
      renewal.update!(status: :invoiced, stripe_invoice_id: 'in_1')
      expect(client).to receive(:pay_invoice_out_of_band).with('in_1', paid_via: 'inter')

      described_class.new(renewal: renewal, client: client).register_payment!(paid_via: 'inter')

      expect(renewal.reload).to have_attributes(status: 'paid', paid_via: 'inter')
      expect(LicenseRenewal.status_pending.last.due_on).to eq(renewal.due_on + 12.months)
    end
  end

  describe '#enable_option!' do
    it 'releases the recurring card and records it' do
      described_class.new(renewal: renewal).enable_option!('card_recurring')

      expect(renewal.reload.card_recurring_available?).to be(true)
      expect(account.billing_events.last).to have_attributes(event: 'renewal_option_enabled')
    end
  end

  describe '#adjust_amount!' do
    it 'drops the payment the customer had opened, so they pick again at the new amount' do
      renewal.update!(payment_method: 'pix', inter_txid: 'tx1', inter_pix_payload: 'pix')

      described_class.new(renewal: renewal).adjust_amount!(amount: 700_000, reason: 'Negociado')

      expect(renewal.reload).to have_attributes(amount_override: 700_000, payment_method: nil, inter_pix_payload: nil)
      expect(account.billing_events.last.metadata).to include('to' => 700_000, 'reason' => 'Negociado')
    end

    it 'asks for the reason' do
      expect { described_class.new(renewal: renewal).adjust_amount!(amount: 700_000, reason: '') }
        .to raise_error(described_class::InvalidTransition, /motivo/)
    end
  end

  describe '#cancel!' do
    it 'cancels an open period and suspends the account at once' do
      described_class.new(renewal: renewal).cancel!(reason: 'Desistiu')

      expect(renewal.reload).to have_attributes(status: 'cancelled', cancel_reason: 'Desistiu')
      expect(renewal.cancelled_at).to be_present
      expect(account.reload.status).to eq('suspended')
    end

    it 'cancels a renewal paid within 7 days, with the period its payment opened' do
      renewal.update!(status: :paid, paid_at: 3.days.ago)
      next_period = create(:license_renewal, account: account, due_on: renewal.due_on + 12.months)

      described_class.new(renewal: renewal).cancel!(reason: 'Cláusula 9.4')

      expect(renewal.reload.status).to eq('cancelled')
      expect(next_period.reload.status).to eq('cancelled')
    end

    it 'refuses a renewal paid more than 7 days ago' do
      renewal.update!(status: :paid, paid_at: 8.days.ago)

      expect { described_class.new(renewal: renewal).cancel!(reason: 'Tarde') }
        .to raise_error(described_class::InvalidTransition, /não pode mais ser cancelada/)
    end
  end
end
