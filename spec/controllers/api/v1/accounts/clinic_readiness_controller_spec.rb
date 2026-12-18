require 'rails_helper'

RSpec.describe 'Clinic readiness API', type: :request do
  let(:account) { create(:account, internal_onboarding_migrated: true) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:url) { "/api/v1/accounts/#{account.id}/clinic_readiness" }

  it 'returns the readiness, the active tools and the recent clinic changes to an administrator' do
    create(:account_ai_tool, account: account, ai_tool: create(:ai_tool, key: 'rag_agent', name: 'Base'))
    create(:account_ai_tool, account: account, enabled: false)
    Current.user = admin
    create(:clinic_unit, account: account, name: 'Centro')
    Current.user = nil

    get url, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    payload = response.parsed_body['payload']
    expect(payload).to include('locked' => true, 'band' => 'red', 'essential_progress' => { 'done' => 0, 'total' => 4 })
    expect(payload['tools']).to eq([{ 'key' => 'rag_agent', 'name' => 'Base' }])
    expect(payload['recent_changes'].first).to include('action' => 'create', 'auditable_type' => 'ClinicUnit', 'auditable_label' => 'Centro',
                                                       'actor_name' => admin.name)
  end

  it 'lets a manager in' do
    manager = create(:user, account: account, role: :manager)

    get url, headers: manager.create_new_auth_token, as: :json
    expect(response).to have_http_status(:success)
  end

  it 'is closed to an agent' do
    agent = create(:user, account: account, role: :agent)

    get url, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it 'is not found for an account still on the Dashboard' do
    account.update!(internal_onboarding_migrated: false)

    get url, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:not_found)
  end
end
