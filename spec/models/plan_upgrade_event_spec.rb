require 'rails_helper'

RSpec.describe PlanUpgradeEvent do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }

  it 'accepts only the known screens' do
    expect(described_class.new(account: account, user: user, kind: :lock_click, screen: 'agenda_new')).to be_valid
    expect(described_class.new(account: account, user: user, kind: :lock_click, screen: 'reports')).not_to be_valid
  end

  it 'tells the sales team only on a contract click' do
    expect { described_class.create!(account: account, user: user, kind: :lock_click, screen: 'agenda_new') }
      .not_to have_enqueued_job(PlanUpgrade::NotifyJob)
    expect { described_class.create!(account: account, user: user, kind: :contract_click, screen: 'agenda_new') }
      .to have_enqueued_job(PlanUpgrade::NotifyJob)
  end
end
