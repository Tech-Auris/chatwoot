require 'rails_helper'

RSpec.describe 'Agents API access profiles', type: :request do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:manager) { create(:user, account: account, role: :manager) }
  let(:other_manager) { create(:user, account: account, role: :manager) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:agent_profile) { create(:access_profile, account: account, base_role: :agent) }
  let(:manager_profile) { create(:access_profile, account: account, base_role: :manager) }

  def update_agent(target, params, as:)
    patch "/api/v1/accounts/#{account.id}/agents/#{target.id}", params: { agent: params }, headers: as.create_new_auth_token, as: :json
  end

  def membership(user)
    account.account_users.find_by(user: user)
  end

  it 'lets a manager give a profile to an agent and to another manager' do
    update_agent(agent, { access_profile_id: agent_profile.id }, as: manager)
    expect(response).to have_http_status(:success)
    expect(response.parsed_body).to include('access_profile_id' => agent_profile.id, 'access_profile_name' => agent_profile.name)

    update_agent(other_manager, { access_profile_id: manager_profile.id }, as: manager)
    expect(response).to have_http_status(:success)
    expect(membership(other_manager).access_profile).to eq(manager_profile)
  end

  it 'records the assignment in the change history and tells the member tabs' do
    expect { update_agent(agent, { access_profile_id: agent_profile.id }, as: admin) }
      .to have_enqueued_job(ActionCableBroadcastJob).with([agent.pubsub_token], 'feature_access.changed', { account_id: account.id })

    log = ActivityLog.where(auditable_type: 'AccountUser', auditable_id: membership(agent).id, action: 'update').last
    expect(log.audited_changes).to include('access_profile_id' => [nil, agent_profile.id])
  end

  it 'clears the profile when it is sent empty' do
    membership(agent).update!(access_profile: agent_profile)

    update_agent(agent, { access_profile_id: '' }, as: admin)

    expect(response).to have_http_status(:success)
    expect(membership(agent).reload.access_profile_id).to be_nil
  end

  it 'refuses anyone changing their own profile' do
    update_agent(manager, { access_profile_id: manager_profile.id }, as: manager)
    expect(response).to have_http_status(:forbidden)

    update_agent(admin, { access_profile_id: '' }, as: admin)
    expect(response).to have_http_status(:forbidden)
    expect(membership(manager).reload.access_profile_id).to be_nil
  end

  it 'refuses a manager touching an administrator' do
    update_agent(admin, { access_profile_id: manager_profile.id }, as: manager)

    expect(response).to have_http_status(:unauthorized)
  end

  it 'refuses a profile of another base role, of another account, or for an administrator' do
    update_agent(agent, { access_profile_id: manager_profile.id }, as: admin)
    expect(response).to have_http_status(:unprocessable_entity)

    update_agent(agent, { access_profile_id: create(:access_profile).id }, as: admin)
    expect(response).to have_http_status(:unprocessable_entity)

    other_admin = create(:user, account: account, role: :administrator)
    update_agent(other_admin, { access_profile_id: agent_profile.id }, as: admin)
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'refuses a profile for the AI user' do
    allow(Conversation).to receive(:ai_user_id).and_return(agent.id)

    update_agent(agent, { access_profile_id: agent_profile.id }, as: admin)

    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'accepts the profile of the new role in the same request that changes it' do
    update_agent(agent, { role: 'manager', access_profile_id: manager_profile.id }, as: admin)

    expect(response).to have_http_status(:success)
    expect(membership(agent).reload).to have_attributes(role: 'manager', access_profile_id: manager_profile.id)
  end

  it 'gives the profile on creation' do
    post "/api/v1/accounts/#{account.id}/agents",
         params: { agent: { name: 'Nova', email: 'nova@example.com', role: 'agent', access_profile_id: agent_profile.id } },
         headers: manager.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(membership(User.from_email('nova@example.com')).access_profile).to eq(agent_profile)
  end
end
