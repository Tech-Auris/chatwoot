require 'rails_helper'

RSpec.describe 'Access profiles API', type: :request do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:manager) { create(:user, account: account, role: :manager) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:base_path) { "/api/v1/accounts/#{account.id}/access_profiles" }
  let(:profile) { create(:access_profile, account: account, name: 'Recepção restrita', permissions: { 'contacts.view_pii' => false }) }
  let(:default_agent_profile) { account.access_profiles.defaults.find_by(base_role: :agent) }
  let(:default_manager_profile) { account.access_profiles.defaults.find_by(base_role: :manager) }

  describe 'GET /access_profiles' do
    it 'lists the default profiles first, then the others, with their member count' do
      account.account_users.find_by(user: agent).update!(access_profile: profile)
      create(:user, account: account, role: :agent)
      create(:access_profile)

      get base_path, headers: manager.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(response.parsed_body['payload'].pluck('name', 'default', 'members_count'))
        .to eq([['Gerente', true, 1], ['Atendente', true, 1], ['Recepção restrita', false, 1]])
    end

    it 'refuses agents' do
      get base_path, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'GET /access_profiles/catalog' do
    it 'returns the capabilities with each role default and ceiling' do
      get "#{base_path}/catalog", headers: admin.create_new_auth_token, as: :json

      export = response.parsed_body['payload'].find { |item| item['key'] == 'contacts.export' }
      expect(export).to include('group' => 'contacts', 'requires' => ['contacts.view_pii'],
                                'defaults' => { 'agent' => false, 'manager' => true }, 'grantable_to' => %w[agent manager])
      expect(response.parsed_body['groups']).to eq(%w[modules tickets conversations patient_data contacts ai_team])
    end
  end

  describe 'POST /access_profiles' do
    let(:params) do
      { access_profile: { name: 'Recepção', base_role: 'agent', permissions: { 'contacts.view_pii' => false, 'module.funnel' => true } } }
    end

    it 'lets a manager create a profile and keeps only what differs from the role default' do
      post base_path, params: params, headers: manager.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(account.access_profiles.last.permissions).to eq('contacts.view_pii' => false)
      expect(ActivityLog.where(auditable_type: 'AccessProfile', action: 'create').count).to eq(1)
    end

    it 'refuses a capability outside the base role ceiling' do
      params[:access_profile][:permissions] = { 'conversations.all_inboxes' => true }

      post base_path, params: params, headers: manager.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'refuses a capability the catalog does not know' do
      params[:access_profile][:permissions] = { 'account.settings' => true }

      post base_path, params: params, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'refuses a repeated name' do
      profile
      params[:access_profile][:name] = 'recepção RESTRITA'

      post base_path, params: params, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'refuses agents' do
      post base_path, params: params, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'PATCH /access_profiles/:id' do
    it 'updates the profile and tells the open tabs of its members' do
      account.account_users.find_by(user: agent).update!(access_profile: profile)

      expect do
        patch "#{base_path}/#{profile.id}", params: { access_profile: { permissions: { 'contacts.view_pii' => true } } },
                                            headers: admin.create_new_auth_token, as: :json
      end.to have_enqueued_job(ActionCableBroadcastJob).with([agent.pubsub_token], 'feature_access.changed', { account_id: account.id })

      expect(response).to have_http_status(:success)
      expect(profile.reload.permissions).to eq({})
    end

    it 'refuses a manager editing the profile she holds' do
      manager_profile = create(:access_profile, account: account, base_role: :manager)
      account.account_users.find_by(user: manager).update!(access_profile: manager_profile)

      patch "#{base_path}/#{manager_profile.id}", params: { access_profile: { name: 'Outro' } },
                                                  headers: manager.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it 'lets a manager edit the default agent profile and tells the members without a profile' do
      expect do
        patch "#{base_path}/#{default_agent_profile.id}", params: { access_profile: { permissions: { 'contacts.export' => true } } },
                                                          headers: manager.create_new_auth_token, as: :json
      end.to have_enqueued_job(ActionCableBroadcastJob).with([agent.pubsub_token], 'feature_access.changed', { account_id: account.id })

      expect(response).to have_http_status(:success)
      expect(default_agent_profile.reload.permissions).to eq('contacts.export' => true)
    end

    it 'lets only administrators edit the default manager profile' do
      params = { access_profile: { permissions: { 'contacts.delete' => false } } }

      patch "#{base_path}/#{default_manager_profile.id}", params: params, headers: manager.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unauthorized)

      patch "#{base_path}/#{default_manager_profile.id}", params: params, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:success)
    end

    it 'refuses a new base role for a default profile' do
      patch "#{base_path}/#{default_agent_profile.id}", params: { access_profile: { base_role: 'manager' } },
                                                        headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'does not reach a profile of another account' do
      other = create(:access_profile)

      patch "#{base_path}/#{other.id}", params: { access_profile: { name: 'Outro' } }, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'DELETE /access_profiles/:id' do
    it 'brings the members back to the role default' do
      membership = account.account_users.find_by(user: agent)
      membership.update!(access_profile: profile)

      delete "#{base_path}/#{profile.id}", headers: manager.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(membership.reload.access_profile_id).to be_nil
      expect(ActivityLog.where(auditable_type: 'AccessProfile', action: 'destroy').count).to eq(1)
    end

    it 'never deletes a default profile' do
      delete "#{base_path}/#{default_agent_profile.id}", headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(default_agent_profile.reload).to be_present
    end

    it 'refuses a manager deleting the profile she holds' do
      manager_profile = create(:access_profile, account: account, base_role: :manager)
      account.account_users.find_by(user: manager).update!(access_profile: manager_profile)

      delete "#{base_path}/#{manager_profile.id}", headers: manager.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(manager_profile.reload).to be_present
    end
  end
end
