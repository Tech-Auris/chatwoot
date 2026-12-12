require 'rails_helper'

RSpec.describe Mfa::EnforcementService do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:service) { described_class.new(user: admin) }

  before { allow(Chatwoot).to receive(:mfa_enabled?).and_return(true) }

  it 'starts a 7-day window for an account administrator without MFA' do
    freeze_time do
      expect(service.setup_deadline).to eq(7.days.from_now)
      expect(service).not_to be_overdue
    end
  end

  it 'is overdue once the window is over, until a new one is granted' do
    admin.update!(mfa_required_since: 8.days.ago)
    expect(service).to be_overdue

    service.restart_grace_period!
    expect(service).not_to be_overdue
  end

  it 'applies to super admins without any account' do
    super_admin = create(:super_admin)

    expect(described_class.new(user: super_admin).setup_deadline).to be_present
  end

  it 'does not apply to agents' do
    agent = create(:user, account: account, role: :agent)

    expect(described_class.new(user: agent).setup_deadline).to be_nil
  end

  it 'has nothing pending, and forgets the window, once MFA is set up' do
    admin.update!(mfa_required_since: 8.days.ago, otp_required_for_login: true)

    expect(service.setup_deadline).to be_nil
    expect(admin.reload.mfa_required_since).to be_nil
  end

  it 'does not apply when the installation cannot offer MFA' do
    allow(Chatwoot).to receive(:mfa_enabled?).and_return(false)
    admin.update!(mfa_required_since: 8.days.ago)

    expect(service).not_to be_overdue
  end
end
