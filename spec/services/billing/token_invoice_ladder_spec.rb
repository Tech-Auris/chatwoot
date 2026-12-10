require 'rails_helper'

RSpec.describe Billing::TokenInvoiceLadder do
  let(:account) { create(:account, token_payment_method: :card, token_payment_method_id: 'pm_1') }
  let(:token_invoice) do
    account.token_invoices.create!(stripe_invoice_id: 'in_1', period: '2026-11', amount: 81_240, due_on: Date.new(2026, 12, 5),
                                   hosted_invoice_url: 'https://invoice.stripe.com/in_1')
  end
  let(:stripe) { instance_double(Integrations::Stripe::Client) }
  let(:stripe_status) { 'open' }

  def stripe_invoice(status)
    Stripe::Invoice.construct_from(id: 'in_1', status: status)
  end

  # The daily job runs at 07:00 in São Paulo.
  def run_on(day)
    travel_to(Time.zone.parse("2026-12-#{day} 07:00 -03:00")) { described_class.new(token_invoice.reload).advance! }
  end

  def events
    account.billing_events.order(:id).pluck(:event)
  end

  before do
    allow(Integrations::Stripe::Client).to receive(:new).and_return(stripe)
    allow(stripe).to receive(:retrieve_invoice) { stripe_invoice(stripe_status) }
    allow(stripe).to receive(:charge_invoice).and_return(stripe_invoice('open'))
  end

  it 'does nothing before the due date' do
    run_on('04')

    expect(stripe).not_to have_received(:charge_invoice)
    expect(token_invoice.reload.charge_attempted_at).to be_nil
  end

  describe 'day 5, the due date' do
    it 'charges the saved card once' do
      run_on('05')
      run_on('05')

      expect(stripe).to have_received(:charge_invoice).with('in_1', payment_method_id: 'pm_1').once
      expect(events).to eq(%w[token_charge_attempted])
    end

    it 'settles the invoice when the card goes through' do
      allow(stripe).to receive(:charge_invoice).and_return(stripe_invoice('paid'))

      run_on('05')

      expect(token_invoice.reload).to be_status_paid
      expect(events).to eq(%w[token_charge_attempted token_payment_received])
    end

    it 'does not charge an account that pays by boleto' do
      account.update!(token_payment_method: :boleto)

      run_on('05')

      expect(stripe).not_to have_received(:charge_invoice)
    end
  end

  describe 'day 6, not paid' do
    it 'warns the customer once' do
      run_on('05')

      expect { run_on('06') }.to have_enqueued_job(Billing::TokenNoticeJob)
        .with(account.id, 'token_overdue', "token_invoice:#{token_invoice.id}", token_invoice.id)
      expect { run_on('07') }.not_to have_enqueued_job(Billing::TokenNoticeJob)
      expect(account.reload).to be_active
    end

    it 'settles instead of warning when Stripe has it paid (a lost webhook)' do
      allow(stripe).to receive(:retrieve_invoice).and_return(stripe_invoice('paid'))

      expect { run_on('06') }.not_to have_enqueued_job(Billing::TokenNoticeJob)
      expect(token_invoice.reload).to be_status_paid
    end
  end

  describe 'day 11, still not paid' do
    before do
      run_on('05')
      run_on('06')
    end

    it 'keeps the AI on until day 10' do
      run_on('10')

      expect(account.reload).to be_active
    end

    it 'turns the AI off, never the account, and says so' do
      expect { run_on('11') }.to have_enqueued_job(Billing::TokenNoticeJob).with(account.id, 'token_ai_disabled', anything, anything)

      expect(account.reload).to have_attributes(status: 'ai_disabled', billing_ai_hold_reasons: ['token_overdue'])
      expect(account).to be_accessible
    end

    it 'does not send the "AI off" notice when the license had the AI off already' do
      Billing::DelinquencyLadder.new(account).start!(invoice: Stripe::Invoice.construct_from(id: 'in_license'))

      expect { run_on('11') }.not_to have_enqueued_job(Billing::TokenNoticeJob).with(account.id, 'token_ai_disabled', anything, anything)
      expect(account.reload.billing_ai_hold_reasons).to eq(['token_overdue'])
    end
  end

  describe 'paid' do
    it 'before the shutoff: settles with no "payment received" notice' do
      expect { described_class.new(token_invoice).settle!(paid_via: 'stripe') }.not_to have_enqueued_job(Billing::TokenNoticeJob)

      expect(token_invoice.reload).to have_attributes(status: 'paid', paid_at: be_present)
    end

    it 'after the shutoff: gives the AI back at once and says so' do
      run_on('06')
      run_on('11')

      expect { described_class.new(token_invoice.reload).settle!(paid_via: 'stripe') }
        .to have_enqueued_job(Billing::TokenNoticeJob).with(account.id, 'token_paid', anything, anything)
      expect(account.reload).to have_attributes(status: 'active', billing_ai_hold_reasons: [])
    end

    it 'keeps the AI off while another invoice past its shutoff is unpaid' do
      other = account.token_invoices.create!(stripe_invoice_id: 'in_2', period: '2026-10', due_on: Date.new(2026, 11, 5),
                                             ai_off_at: 1.month.ago)
      run_on('06')
      run_on('11')

      described_class.new(token_invoice.reload).settle!

      expect(account.reload).to be_ai_disabled
      described_class.new(other).settle!
      expect(account.reload).to be_active
    end

    it 'is idempotent' do
      ladder = described_class.new(token_invoice)
      ladder.settle!
      ladder.settle!

      expect(events).to eq(%w[token_payment_received])
    end
  end

  it 'lets go of the AI when the invoice is voided' do
    run_on('06')
    run_on('11')

    described_class.new(token_invoice.reload).void!

    expect(token_invoice.reload).to be_status_void
    expect(account.reload).to be_active
  end
end
