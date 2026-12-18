require 'rails_helper'

RSpec.describe 'Auris Agents upgrade interest API', type: :request do
  let(:account) { create(:account, virtual_clinic_enabled: true) }
  let(:agent) { create(:user, account: account, role: :agent) }

  it 'registers the interest in a padlocked feature' do
    post "/api/v2/accounts/#{account.id}/virtual_clinic/upgrade_interest", params: { feature: 'routines' },
                                                                           headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(account.virtual_clinic_audit_logs.last).to have_attributes(action: 'upgrade_interest', user_id: agent.id,
                                                                      details: { 'feature' => 'routines' })
  end
end
