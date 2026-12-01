require 'rails_helper'

RSpec.describe Mfa::EnforceDeadlineJob do
  let(:account) { create(:account) }
  let(:overdue) { create(:user, account: account, role: :administrator) }
  let(:pending_setup) { create(:user, account: account, role: :administrator) }

  before do
    allow(Chatwoot).to receive(:mfa_enabled?).and_return(true)
    overdue.create_new_auth_token
    pending_setup.create_new_auth_token
    overdue.update!(mfa_required_since: 8.days.ago)
  end

  it 'ends the sessions of overdue administrators only, keeping the API token' do
    described_class.perform_now

    expect(overdue.reload.tokens).to be_empty
    expect(overdue.access_token).to be_present
    expect(pending_setup.reload.tokens).not_to be_empty
    expect(pending_setup.mfa_required_since).to be_present
  end
end
