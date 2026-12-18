require 'rails_helper'

RSpec.describe Billing::DelinquencyLadderJob do
  let!(:overdue) { create(:account, status: :ai_disabled, billing_overdue_since: 11.days.ago, billing_hold_status: :ai_disabled) }
  let!(:on_time) { create(:account) }

  it 'moves the overdue accounts down the ladder' do
    described_class.perform_now

    expect(overdue.reload).to be_suspended
    expect(on_time.reload).to be_active
  end

  it 'looks for the older monthly customers first, and goes on when Stripe is down' do
    scan = instance_double(Billing::LegacyMonthlyOverdueScan)
    allow(Billing::LegacyMonthlyOverdueScan).to receive(:new).and_return(scan)
    allow(scan).to receive(:perform).and_raise(Integrations::Stripe::Client::ProviderUnavailable)

    described_class.perform_now

    expect(scan).to have_received(:perform)
    expect(overdue.reload).to be_suspended
  end

  it 'runs every morning at 07:00 São Paulo' do
    entry = YAML.load_file(Rails.root.join('config/schedule.yml'))['billing_delinquency_ladder_job']

    expect(entry).to include('cron' => '0 10 * * *', 'class' => described_class.name)
  end
end
