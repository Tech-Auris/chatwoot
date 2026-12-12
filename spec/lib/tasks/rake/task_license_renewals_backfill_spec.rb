require 'rake'
require 'rails_helper'

RSpec.describe Rake::Task do
  subject(:task) { described_class['license_renewals:backfill'] }

  before do
    Rails.application.load_tasks if described_class.tasks.empty?
    task.reenable
  end

  it 'opens the next period of the manual-payment long plans that have none, once' do
    asaas = create(:account_subscription, billing_cycle: 'annual', payment_method: 'card', cycle_started_on: Date.new(2026, 3, 15))
    create(:account_subscription, billing_cycle: 'monthly', payment_method: 'card')
    create(:account_subscription, billing_cycle: 'annual', payment_method: 'card_recurring')

    travel_to(Date.new(2026, 12, 12)) do
      expect { task.invoke }.to output(/License periods opened: 1/).to_stdout
      task.reenable
      expect { task.invoke }.to output(/License periods opened: 0/).to_stdout
    end

    expect(LicenseRenewal.where(account: asaas.account).pluck(:due_on)).to eq([Date.new(2027, 3, 15)])
  end
end
