require 'rails_helper'

RSpec.describe Billing::SubscriptionAccountResolver do
  let(:account) { create(:account) }
  let!(:quote) { create(:sales_quote, account: account, status: :converted, stripe_subscription_id: 'sub_1') }

  def invoice(**attributes)
    Stripe::Invoice.construct_from({ id: 'in_1' }.merge(attributes))
  end

  it 'finds the account by the subscription kept on the proposal' do
    result = described_class.call(invoice(parent: { subscription_details: { subscription: 'sub_1' } }))

    expect(result).to eq(account: account, sales_quote: quote)
  end

  it 'reads the subscription at the top level on older API versions' do
    expect(described_class.call(invoice(subscription: 'sub_1'))).to eq(account: account, sales_quote: quote)
  end

  # Monthly sales made before the subscription id was kept on the proposal.
  it 'falls back to the proposal the checkout stamped on the subscription' do
    monthly = create(:sales_quote, account: create(:account), status: :converted)

    result = described_class.call(invoice(parent: { subscription_details: { subscription: 'sub_monthly',
                                                                            metadata: { sales_quote_id: monthly.id.to_s } } }))

    expect(result).to eq(account: monthly.account, sales_quote: monthly)
  end

  it 'ignores invoices no account owns' do
    expect(described_class.call(invoice(parent: { subscription_details: { subscription: 'sub_unknown' } }))).to be_nil
    expect(described_class.call(invoice(metadata: { aurischat_billing_source: 'token_batch' }, subscription: 'sub_1'))).to be_nil
  end

  it 'finds an older monthly customer by the Stripe customer, only while on that track' do
    older = create(:account, stripe_customer_id: 'cus_old')
    expect(described_class.call(invoice(customer: 'cus_old', subscription: 'sub_old'))).to be_nil

    older.update!(billing_overdue_since: Time.current, billing_ladder_track: 'legacy_monthly')
    expect(described_class.call(invoice(customer: 'cus_old', subscription: 'sub_old'))).to eq(account: older, sales_quote: nil)
    expect(described_class.call(invoice(customer: 'cus_old', metadata: { aurischat_billing_source: 'token_batch' }))).to be_nil
  end

  it 'ignores a proposal that has not become an account yet' do
    quote.update!(account: nil)

    expect(described_class.call(invoice(subscription: 'sub_1'))).to be_nil
  end
end
