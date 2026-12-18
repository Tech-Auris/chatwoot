require 'rails_helper'

RSpec.describe 'Plan upgrade events API', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/plan_upgrade_events" }

  it 'records the click of any member of a Free account' do
    post url, params: { kind: 'lock_click', screen: 'agenda_block' }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:created)
    event = account.plan_upgrade_events.last
    expect(event).to have_attributes(user: agent, kind: 'lock_click', screen: 'agenda_block')
  end

  it 'refuses an account already on the Padrão plan' do
    account.update!(erp_enabled: true)

    post url, params: { kind: 'contract_click', screen: 'proposals' }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(account.plan_upgrade_events).to be_empty
  end

  it 'refuses an unknown click or screen' do
    post url, params: { kind: 'hover', screen: 'proposals' }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    post url, params: { kind: 'lock_click', screen: 'reports' }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'does not let a user of another account record on this one' do
    other = create(:user, account: create(:account), role: :administrator)

    post url, params: { kind: 'lock_click', screen: 'proposals' }, headers: other.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(account.plan_upgrade_events).to be_empty
  end
end
