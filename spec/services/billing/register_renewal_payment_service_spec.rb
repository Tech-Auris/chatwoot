require 'rails_helper'

RSpec.describe Billing::RegisterRenewalPaymentService do
  let(:client) { instance_double(Integrations::Stripe::Client) }
  let(:account) { create(:account, stripe_customer_id: 'cus_1') }
  let(:quote) { create(:sales_quote, status: :converted, billing_cycle: :annual, account: account) }
  let(:renewal) do
    create(:license_renewal, account: account, sales_quote: quote, due_on: Date.new(2027, 3, 10), amount: 900_000, payment_method: 'pix')
  end

  before do
    allow(client).to receive_messages(create_invoice: Struct.new(:id).new('in_9'))
    allow(client).to receive(:pay_invoice_out_of_band)
  end

  def register(paid_via: 'inter', **)
    described_class.new(renewal: renewal, paid_via: paid_via, client: client, **).perform
  end

  it 'settles the period in Stripe, pays it and opens the next one on the same date a cycle later' do
    register

    expect(client).to have_received(:create_invoice).with(hash_including(items: [hash_including(unit_amount: 810_000)]))
    expect(client).to have_received(:pay_invoice_out_of_band).with('in_9', paid_via: 'inter')
    expect(renewal.reload).to have_attributes(status: 'paid', paid_via: 'inter', stripe_invoice_id: 'in_9')
    expect(LicenseRenewal.status_pending.last.due_on).to eq(Date.new(2028, 3, 10))
  end

  it 'does nothing twice for a repeated webhook' do
    register
    register

    expect(client).to have_received(:create_invoice).once
    expect(LicenseRenewal.count).to eq(2)
  end

  it 'takes the account off the delinquency ladder' do
    account.update!(billing_overdue_since: 2.days.ago, status: :ai_disabled, status_before_billing: :active, billing_hold_status: :ai_disabled)

    register

    expect(account.reload).to have_attributes(status: 'active', billing_overdue_since: nil)
  end

  it 'confirms the renewal to the customer and comments on the deal' do
    expect { register }.to have_enqueued_job(Billing::RenewalNoticeJob).with(account.id, 'renewal_paid', '2027-03-10', renewal.id)
                                                                       .and have_enqueued_job(Billing::RenewalClickupCommentJob)
  end

  it 'leaves the renewal of a recurring card to Stripe' do
    subscription = create(:account_subscription, account: account, payment_method: 'pix')
    renewal.update!(payment_method: 'card_recurring')

    register(paid_via: 'stripe', stripe_subscription_id: 'sub_1')

    expect(client).not_to have_received(:create_invoice)
    expect(LicenseRenewal.count).to eq(1)
    expect(subscription.reload).to have_attributes(payment_method: 'card_recurring', stripe_subscription_id: 'sub_1')
  end
end
