require 'rails_helper'

RSpec.describe Billing::ApplyRenewalCyclesJob do
  let(:account) { create(:account) }
  let!(:subscription) do
    create(:account_subscription, account: account, billing_cycle: 'semiannual', cycle_started_on: Date.new(2026, 9, 15))
  end

  before do
    create(:license_renewal, account: account, sales_quote: nil, due_on: Date.new(2027, 3, 15), status: :paid, billing_cycle: 'annual')
  end

  it 'moves the customer to the new cycle only on the due date of the renewal' do
    travel_to(Time.zone.local(2027, 3, 14, 15)) { described_class.perform_now }
    expect(subscription.reload.billing_cycle).to eq('semiannual')

    travel_to(Time.zone.local(2027, 3, 15, 15)) { described_class.perform_now }
    expect(subscription.reload).to have_attributes(billing_cycle: 'annual', cycle_started_on: Date.new(2027, 3, 15))
    expect(subscription.renews_on(Date.new(2027, 3, 16))).to eq(Date.new(2028, 3, 15))
    expect(account.billing_events.where(event: 'renewal_cycle_changed').count).to eq(1)
  end
end
