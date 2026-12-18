require 'rails_helper'

RSpec.describe Webhooks::Asaas::PaymentEventHandler do
  let(:stripe_client) { instance_double(Integrations::Stripe::Client) }
  let!(:quote) do
    create(:sales_quote, status: :signed, payment_method: :boleto, billing_cycle: :semiannual,
                         total_amount: 538_200, prospect_name: 'Fábio Rocha',
                         prospect_email: 'fabio@clinica.com', company_name: 'Clínica Cinco',
                         asaas_customer_id: 'cus_1', asaas_installment_id: 'inst_carne_1')
  end

  def payment(overrides = {})
    {
      'id' => 'pay_boleto_1', 'customer' => 'cus_1', 'installment' => 'inst_carne_1',
      'installmentNumber' => 1, 'value' => 897.00, 'billingType' => 'BOLETO',
      'status' => 'RECEIVED', 'dueDate' => '2026-09-20', 'paymentDate' => '2026-09-20'
    }.merge(overrides)
  end

  before do
    # RegisterAsaasPaymentService reaches for Stripe on the conversion path
    # and enqueues the ClickUp sync; stub both so the webhook tests stay
    # fast and do not depend on real Stripe fixtures.
    allow(Integrations::Stripe::Client).to receive(:new).and_return(stripe_client)
    allow(stripe_client).to receive_messages(create_customer: Struct.new(:id).new('cus_stripe'),
                                             create_invoice: Struct.new(:id).new('in_1'))
    allow(stripe_client).to receive(:update_customer)
    allow(stripe_client).to receive(:list_tax_ids).and_return(Struct.new(:data).new([]))
    allow(stripe_client).to receive(:pay_invoice_out_of_band)
    allow(Sales::ClickupCrmSyncJob).to receive(:perform_later)
  end

  describe 'received / confirmed events' do
    it 'records the parcel in the audit trail' do
      described_class.new(event: 'PAYMENT_RECEIVED', payment: payment).perform

      row = SalesAsaasInstallmentPayment.find_by!(asaas_payment_id: 'pay_boleto_1')
      expect(row).to have_attributes(sales_quote: quote, asaas_installment_id: 'inst_carne_1',
                                     installment_number: 1, amount_cents: 89_700,
                                     status: 'received')
    end

    # First money-in on a signed sale mirrors the manual button — the sale
    # is settled on Stripe, the account is created, and the CRM sync job
    # is enqueued.
    it 'converts the sale on the first received parcel' do
      described_class.new(event: 'PAYMENT_RECEIVED', payment: payment).perform

      expect(quote.reload.status).to eq('converted')
      expect(quote.account).to be_present
    end

    # The boleto was issued before the proposal was cancelled: money received wins.
    it 'still converts a cancelled sale on the first received parcel' do
      quote.update!(status: :cancelled)

      described_class.new(event: 'PAYMENT_RECEIVED', payment: payment).perform

      expect(quote.reload.status).to eq('converted')
    end

    it 'does not double-convert when a second parcel lands' do
      described_class.new(event: 'PAYMENT_RECEIVED', payment: payment).perform
      accounts_before = Account.count

      described_class.new(event: 'PAYMENT_RECEIVED', payment: payment(overrides: {}).merge('id' => 'pay_boleto_2', 'installmentNumber' => 2)).perform

      expect(Account.count).to eq(accounts_before)
      expect(SalesAsaasInstallmentPayment.where(sales_quote: quote).count).to eq(2)
    end

    # AsaaS retries an unacknowledged webhook until it gets a 200. Handling
    # the same payment id twice is a no-op on our side.
    it 'is idempotent for the same payment id' do
      described_class.new(event: 'PAYMENT_RECEIVED', payment: payment).perform
      described_class.new(event: 'PAYMENT_RECEIVED', payment: payment).perform

      expect(SalesAsaasInstallmentPayment.where(asaas_payment_id: 'pay_boleto_1').count).to eq(1)
    end

    it 'accepts PAYMENT_CONFIRMED the same way it accepts PAYMENT_RECEIVED' do
      described_class.new(event: 'PAYMENT_CONFIRMED', payment: payment).perform

      row = SalesAsaasInstallmentPayment.find_by!(asaas_payment_id: 'pay_boleto_1')
      expect(row.status).to eq('confirmed')
      expect(quote.reload.status).to eq('converted')
    end
  end

  describe 'overdue and refunded events' do
    # Boleto 3 of 6 goes past its due date — record it, but do not touch
    # the sale itself. Finance decides what to do with the customer.
    it 'records an overdue parcel without touching the sale status' do
      described_class.new(event: 'PAYMENT_OVERDUE', payment: payment.merge('id' => 'pay_boleto_3', 'installmentNumber' => 3)).perform

      row = SalesAsaasInstallmentPayment.find_by!(asaas_payment_id: 'pay_boleto_3')
      expect(row.status).to eq('overdue')
      expect(quote.reload.status).to eq('signed')
    end

    it 'records a refund and leaves the sale as it was' do
      described_class.new(event: 'PAYMENT_REFUNDED', payment: payment).perform

      row = SalesAsaasInstallmentPayment.find_by!(asaas_payment_id: 'pay_boleto_1')
      expect(row.status).to eq('refunded')
    end
  end

  describe 'events that do not apply' do
    it 'ignores an event type we do not act on' do
      described_class.new(event: 'PAYMENT_CREATED', payment: payment).perform

      expect(SalesAsaasInstallmentPayment.count).to eq(0)
    end

    it 'ignores a payment that carries no installment id' do
      described_class.new(event: 'PAYMENT_RECEIVED', payment: payment.merge('installment' => nil)).perform

      expect(SalesAsaasInstallmentPayment.count).to eq(0)
    end

    it 'ignores an installment id we do not know' do
      described_class.new(event: 'PAYMENT_RECEIVED', payment: payment.merge('installment' => 'inst_unknown')).perform

      expect(SalesAsaasInstallmentPayment.count).to eq(0)
    end
  end

  describe 'commercial offers' do
    let(:account) { create(:account) }
    let!(:offer) { create(:commercial_offer, account: account, payment_method: 'card', installments: 2, asaas_installment_id: 'inst_off_1') }

    before do
      create(:account_subscription, account: account)
      stripe = instance_double(Integrations::Stripe::Client, list_products: Struct.new(:data).new([]))
      allow(Integrations::Stripe::Client).to receive(:new).and_return(stripe)
    end

    it 'pays the offer on the first money in, and only once' do
      described_class.new(event: 'PAYMENT_CONFIRMED', payment: payment('installment' => 'inst_off_1')).perform
      described_class.new(event: 'PAYMENT_RECEIVED', payment: payment('installment' => 'inst_off_1')).perform

      expect(offer.reload).to have_attributes(status: 'paid', paid_via: 'asaas')
      expect(offer.upgrade_orders.sole.charge_amount).to eq(24_000)
      expect(account.account_subscription.items.sum(:quantity)).to eq(1)
    end

    it 'ignores an event that is not money in' do
      described_class.new(event: 'PAYMENT_OVERDUE', payment: payment('installment' => 'inst_off_1')).perform

      expect(offer.reload).to be_status_sent
    end
  end

  describe 'upgrades bought on Minha assinatura' do
    let(:account) { create(:account) }
    let!(:order) { create(:upgrade_order, account: account, payment_method: 'card', installments: 2, asaas_installment_id: 'inst_up_1') }

    before { create(:account_subscription, account: account) }

    it 'registers the upgrade on the first money in, and only once' do
      described_class.new(event: 'PAYMENT_RECEIVED', payment: payment('installment' => 'inst_up_1')).perform
      described_class.new(event: 'PAYMENT_CONFIRMED', payment: payment('installment' => 'inst_up_1')).perform

      expect(order.reload.status).to eq('paid')
      expect(account.account_subscription.items.sum(:quantity)).to eq(1)
    end

    it 'matches a 1x card charge by its own id' do
      order.update!(installments: 1, asaas_installment_id: 'pay_single')

      described_class.new(event: 'PAYMENT_RECEIVED', payment: payment('id' => 'pay_single', 'installment' => nil)).perform

      expect(order.reload.status).to eq('paid')
    end
  end

  describe 'the boleto of a token invoice' do
    let(:account) { create(:account, token_payment_method: :boleto) }
    let!(:token_invoice) do
      account.token_invoices.create!(stripe_invoice_id: 'in_tokens', period: '2026-11', due_on: Date.new(2026, 12, 5),
                                     asaas_payment_id: 'pay_tokens', overdue_notice_at: 5.days.ago, ai_off_at: 1.day.ago)
    end

    before { Billing::DelinquencyLadder.new(account).hold!(:token_overdue) }

    it 'marks the Stripe invoice paid and gives the AI back' do
      described_class.new(event: 'PAYMENT_RECEIVED', payment: payment('id' => 'pay_tokens', 'installment' => nil)).perform

      expect(stripe_client).to have_received(:pay_invoice_out_of_band).with('in_tokens', paid_via: 'asaas')
      expect(token_invoice.reload).to be_status_paid
      expect(account.reload).to be_active
    end

    it 'ignores an overdue boleto' do
      described_class.new(event: 'PAYMENT_OVERDUE', payment: payment('id' => 'pay_tokens', 'installment' => nil)).perform

      expect(token_invoice.reload).to be_status_open
    end
  end

  describe 'a license renewal paid on the renewal page' do
    let(:account) { create(:account, stripe_customer_id: 'cus_renewal') }
    let!(:renewal) do
      create(:license_renewal, account: account, sales_quote: nil, asaas_installment_id: 'inst_renewal_1', payment_method: 'card')
    end

    it 'renews it on the first parcel' do
      described_class.new(event: 'PAYMENT_CONFIRMED', payment: payment('installment' => 'inst_renewal_1', 'id' => 'pay_r1')).perform

      expect(renewal.reload).to have_attributes(status: 'paid', paid_via: 'asaas')
    end

    it 'ignores an overdue parcel' do
      described_class.new(event: 'PAYMENT_OVERDUE', payment: payment('installment' => 'inst_renewal_1', 'id' => 'pay_r1')).perform

      expect(renewal.reload.status).to eq('pending')
    end
  end

  it 'opens the license period of a semiannual sale paid on AsaaS' do
    described_class.new(event: 'PAYMENT_RECEIVED', payment: payment).perform

    period = LicenseRenewal.find_by(sales_quote: quote)
    expect(period.due_on).to eq(Date.current + 6.months)
  end
end
