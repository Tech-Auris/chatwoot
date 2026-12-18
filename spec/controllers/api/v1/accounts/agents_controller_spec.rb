require 'rails_helper'

RSpec.describe 'Agents API', type: :request do
  include ActiveJob::TestHelper

  let(:account) { create(:account) }
  let!(:admin) { create(:user, custom_attributes: { test: 'test' }, account: account, role: :administrator) }
  let!(:agent) { create(:user, account: account, email: 'exists@example.com', role: :agent) }

  describe 'GET /api/v1/accounts/{account.id}/agents' do
    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        get "/api/v1/accounts/#{account.id}/agents"

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when it is an authenticated user' do
      let!(:agent) { create(:user, account: account, role: :agent) }

      it 'returns all agents of account' do
        get "/api/v1/accounts/#{account.id}/agents",
            headers: agent.create_new_auth_token,
            as: :json

        expect(response).to have_http_status(:success)
        expect(response).to conform_schema(200)
        expect(response.parsed_body.size).to eq(account.users.count)
      end

      it 'tells when each agent joined the account' do
        get "/api/v1/accounts/#{account.id}/agents", headers: agent.create_new_auth_token, as: :json

        joined = response.parsed_body.find { |item| item['id'] == agent.id }['joined_at']
        expect(joined).to eq(agent.account_users.find_by(account: account).created_at.to_i)
      end

      it 'returns custom fields on agents if present' do
        agent.update!(custom_attributes: { test: 'test' })

        get "/api/v1/accounts/#{account.id}/agents",
            headers: agent.create_new_auth_token,
            as: :json

        expect(response).to have_http_status(:success)
        data = response.parsed_body
        expect(data.first['custom_attributes']['test']).to eq('test')
      end
    end
  end

  describe 'DELETE /api/v1/accounts/{account.id}/agents/:id' do
    let(:other_agent) { create(:user, account: account, role: :agent) }

    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        delete "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}"

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when it is an authenticated user' do
      it 'returns unauthorized for agents' do
        delete "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}",
               headers: agent.create_new_auth_token,
               as: :json

        expect(response).to have_http_status(:unauthorized)
      end

      it 'deletes the agent and user object if associated with only one account' do
        expect(account.users).to include(other_agent)

        perform_enqueued_jobs(only: DeleteObjectJob) do
          delete "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}",
                 headers: admin.create_new_auth_token,
                 as: :json
        end

        expect(response).to have_http_status(:success)
        expect(account.reload.users).not_to include(other_agent)
      end

      it 'deletes only the agent object when user is associated with multiple accounts' do
        other_account = create(:account)
        create(:account_user, account_id: other_account.id, user_id: other_agent.id)

        perform_enqueued_jobs(only: DeleteObjectJob) do
          delete "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}",
                 headers: admin.create_new_auth_token,
                 as: :json
        end

        expect(response).to have_http_status(:success)
        expect(account.reload.users).not_to include(other_agent)
        expect(other_agent.account_users.count).to eq(1) # Should only be associated with other_account now
      end
    end
  end

  describe 'PUT /api/v1/accounts/{account.id}/agents/:id' do
    let(:other_agent) { create(:user, account: account, role: :agent) }

    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        put "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}"

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when it is an authenticated user' do
      params = { name: 'TestUser' }

      it 'returns unauthorized for agents' do
        put "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}",
            params: params,
            headers: agent.create_new_auth_token,
            as: :json

        expect(response).to have_http_status(:unauthorized)
      end

      it 'modifies an agent name' do
        put "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}",
            params: params,
            headers: admin.create_new_auth_token,
            as: :json

        expect(response).to have_http_status(:success)
        expect(response).to conform_schema(200)
        expect(other_agent.reload.name).to eq(params[:name])
      end

      it 'modifies the job title of an agent in this clinic' do
        put "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}",
            params: { title: 'Financeiro' },
            headers: admin.create_new_auth_token,
            as: :json

        expect(response).to have_http_status(:success)
        expect(response.parsed_body['title']).to eq('Financeiro')
        expect(other_agent.account_users.first.title).to eq('Financeiro')
      end

      it 'modifies an agents account user attributes' do
        put "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}",
            params: { role: 'administrator', availability: 'busy', auto_offline: false },
            headers: admin.create_new_auth_token,
            as: :json

        expect(response).to have_http_status(:success)
        response_data = response.parsed_body
        expect(response_data['role']).to eq('administrator')
        expect(response_data['availability_status']).to eq('busy')
        expect(response_data['auto_offline']).to be(false)
        expect(other_agent.account_users.first.role).to eq('administrator')
      end

      it 'sets the inboxes and teams the agent belongs to, in the inbox and team member records' do
        kept_inbox = create(:inbox, account: account)
        dropped_inbox = create(:inbox, account: account)
        create(:inbox_member, inbox: kept_inbox, user: other_agent)
        create(:inbox_member, inbox: dropped_inbox, user: other_agent)
        new_inbox = create(:inbox, account: account)
        team = create(:team, account: account)

        put "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}",
            params: { inbox_ids: [kept_inbox.id, new_inbox.id], team_ids: [team.id] },
            headers: admin.create_new_auth_token,
            as: :json

        expect(response).to have_http_status(:success)
        expect(InboxMember.where(user: other_agent).pluck(:inbox_id)).to contain_exactly(kept_inbox.id, new_inbox.id)
        expect(team.members).to contain_exactly(other_agent)
      end

      it 'keeps the inboxes and teams when the call does not send them' do
        inbox = create(:inbox, account: account)
        create(:inbox_member, inbox: inbox, user: other_agent)

        put "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}",
            params: { name: 'Renamed' },
            headers: admin.create_new_auth_token,
            as: :json

        expect(InboxMember.where(user: other_agent).pluck(:inbox_id)).to eq([inbox.id])
      end

      it 'lists the inboxes and teams the agent is in' do
        inbox = create(:inbox, account: account)
        create(:inbox_member, inbox: inbox, user: other_agent)

        get "/api/v1/accounts/#{account.id}/agents/#{other_agent.id}/memberships",
            headers: admin.create_new_auth_token,
            as: :json

        expect(response.parsed_body).to eq('inbox_ids' => [inbox.id], 'team_ids' => [])
      end
    end
  end

  describe 'POST /api/v1/accounts/{account.id}/agents' do
    let(:other_agent) { create(:user, account: account, role: :agent) }

    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        post "/api/v1/accounts/#{account.id}/agents"

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when it is an authenticated user' do
      params = { name: 'NewUser', email: Faker::Internet.email, role: :agent }

      it 'returns unauthorized for agents' do
        post "/api/v1/accounts/#{account.id}/agents",
             params: params,
             headers: agent.create_new_auth_token,
             as: :json

        expect(response).to have_http_status(:unauthorized)
      end

      it 'creates a new agent' do
        post "/api/v1/accounts/#{account.id}/agents",
             params: params,
             headers: admin.create_new_auth_token,
             as: :json

        expect(response).to have_http_status(:success)
        expect(response).to conform_schema(200)
        expect(response.parsed_body['email']).to eq(params[:email])
        expect(account.users.last.name).to eq('NewUser')
      end

      it 'puts the new agent in the chosen inboxes' do
        inbox = create(:inbox, account: account)

        post "/api/v1/accounts/#{account.id}/agents",
             params: params.merge(email: Faker::Internet.email, inbox_ids: [inbox.id]),
             headers: admin.create_new_auth_token,
             as: :json

        expect(inbox.members.pluck(:email)).to eq([response.parsed_body['email']])
      end
    end
  end

  describe 'POST /api/v1/accounts/{account.id}/agents/bulk_create' do
    let(:emails) { ['test1@example.com', 'test2@example.com', 'test3@example.com'] }
    let(:bulk_create_params) { { emails: emails } }

    context 'when it is an unauthenticated user' do
      it 'returns unauthorized' do
        post "/api/v1/accounts/#{account.id}/agents/bulk_create", params: bulk_create_params

        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'when authenticated as admin' do
      it 'creates multiple agents successfully' do
        expect do
          post "/api/v1/accounts/#{account.id}/agents/bulk_create", params: bulk_create_params, headers: admin.create_new_auth_token
        end.to change(User, :count).by(3)

        expect(response).to have_http_status(:ok)
      end

      it 'ignores errors if account_user already exists' do
        params = { emails: ['exists@example.com', 'test1@example.com', 'test2@example.com'] }

        expect do
          post "/api/v1/accounts/#{account.id}/agents/bulk_create", params: params,
                                                                    headers: admin.create_new_auth_token
        end.to change(User, :count).by(2)

        expect(response).to have_http_status(:ok)
      end
    end
  end

  describe 'as a manager' do
    let!(:manager) { create(:user, account: account, role: :manager) }
    let(:headers) { manager.create_new_auth_token }
    let(:other_manager) { create(:user, account: account, role: :manager) }
    let(:agents_url) { "/api/v1/accounts/#{account.id}/agents" }

    it 'creates an agent with a password, who can sign in without the confirmation email' do
      post agents_url, params: { name: 'Juliana', email: 'juliana@example.com', role: 'agent', password: 'Secret123!' },
                       headers: headers, as: :json

      expect(response).to have_http_status(:success)
      user = User.from_email('juliana@example.com')
      expect(user).to be_confirmed
      expect(user.valid_password?('Secret123!')).to be(true)
    end

    it 'creates another manager' do
      post agents_url, params: { name: 'Rafael', email: 'rafael@example.com', role: 'manager', password: 'Secret123!' },
                       headers: headers, as: :json

      expect(response).to have_http_status(:success)
      expect(account.account_users.find_by(user: User.from_email('rafael@example.com')).role).to eq('manager')
    end

    it 'keeps the password of an email that already has a user' do
      existing = create(:user, email: 'someone@example.com')

      post agents_url, params: { name: 'Someone', email: 'someone@example.com', role: 'agent', password: 'Changed123!' },
                       headers: headers, as: :json

      expect(response).to have_http_status(:success)
      expect(existing.reload.valid_password?('Password1!')).to be(true)
    end

    it 'refuses a weak password' do
      post agents_url, params: { name: 'Weak', email: 'weak@example.com', role: 'agent', password: 'Abc1!' },
                       headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(User.from_email('weak@example.com')).to be_nil
    end

    it 'cannot create an administrator, by name or by enum value' do
      [:administrator, 1].each do |role|
        post agents_url, params: { name: 'Boss', email: "boss-#{role}@example.com", role: role, password: 'Secret123!' },
                         headers: headers, as: :json

        expect(response).to have_http_status(:unauthorized)
      end
      expect(User.where('email LIKE ?', 'boss-%')).to be_empty
    end

    it 'cannot promote an agent to administrator' do
      put "#{agents_url}/#{agent.id}", params: { role: 'administrator' }, headers: headers, as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(agent.account_users.find_by(account: account).role).to eq('agent')
    end

    it 'cannot promote herself to administrator' do
      put "#{agents_url}/#{manager.id}", params: { role: 'administrator' }, headers: headers, as: :json

      expect(response).to have_http_status(:unauthorized)
      expect(manager.account_users.find_by(account: account).role).to eq('manager')
    end

    it 'cannot give a custom role' do
      put "#{agents_url}/#{agent.id}", params: { role: 'agent', custom_role_id: 1 }, headers: headers, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it 'cannot edit, read the memberships of or remove an administrator' do
      put "#{agents_url}/#{admin.id}", params: { name: 'Renamed' }, headers: headers, as: :json
      expect(response).to have_http_status(:unauthorized)

      get "#{agents_url}/#{admin.id}/memberships", headers: headers, as: :json
      expect(response).to have_http_status(:unauthorized)

      delete "#{agents_url}/#{admin.id}", headers: headers, as: :json
      expect(response).to have_http_status(:unauthorized)

      expect(admin.reload.name).not_to eq('Renamed')
      expect(account.users).to include(admin)
    end

    it 'switches an agent to manager and back, and sets the inboxes and teams' do
      inbox = create(:inbox, account: account)
      team = create(:team, account: account)

      put "#{agents_url}/#{agent.id}", params: { role: 'manager', inbox_ids: [inbox.id], team_ids: [team.id] },
                                       headers: headers, as: :json
      expect(response).to have_http_status(:success)
      expect(agent.account_users.find_by(account: account).role).to eq('manager')
      expect(inbox.members).to contain_exactly(agent)
      expect(team.members).to contain_exactly(agent)

      put "#{agents_url}/#{agent.id}", params: { role: 'agent' }, headers: headers, as: :json
      expect(agent.account_users.find_by(account: account).role).to eq('agent')
    end

    it 'removes another manager' do
      delete "#{agents_url}/#{other_manager.id}", headers: headers, as: :json

      expect(response).to have_http_status(:success)
      expect(account.reload.users).not_to include(other_manager)
    end

    it 'sets a new password, confirms the agent and logs it without the value' do
      agent.update_column(:confirmed_at, nil) # rubocop:disable Rails/SkipsModelValidations

      put "#{agents_url}/#{agent.id}", params: { password: 'NewSecret1!', password_confirmation: 'NewSecret1!' },
                                       headers: headers, as: :json

      expect(response).to have_http_status(:success)
      expect(agent.reload).to be_confirmed
      expect(agent.valid_password?('NewSecret1!')).to be(true)
      log = ActivityLog.find_by(auditable_type: 'User', auditable_id: agent.id, account_id: account.id)
      expect(log.audited_changes).to eq('password' => [ActivityLog::FILTERED, ActivityLog::FILTERED])
    end

    it 'does not change the password of someone who is also in another account' do
      create(:account_user, account: create(:account), user: agent)

      put "#{agents_url}/#{agent.id}", params: { name: 'Renamed', password: 'NewSecret1!', password_confirmation: 'NewSecret1!' },
                                       headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to eq(I18n.t('errors.agents.password_not_editable', locale: account.locale))
      expect(agent.reload.valid_password?('Password1!')).to be(true)
      expect(agent.name).not_to eq('Renamed')
    end

    it 'only reaches the users of her own account' do
      other_account = create(:account)
      outsider = create(:user, account: other_account, role: :agent)

      get "/api/v1/accounts/#{other_account.id}/agents", headers: headers, as: :json
      expect(response).to have_http_status(:unauthorized)

      get agents_url, headers: headers, as: :json
      expect(response.parsed_body.pluck('id')).not_to include(outsider.id)

      put "#{agents_url}/#{outsider.id}", params: { name: 'Renamed', password: 'NewSecret1!' }, headers: headers, as: :json
      expect(response).to have_http_status(:not_found)

      delete "#{agents_url}/#{outsider.id}", headers: headers, as: :json
      expect(response).to have_http_status(:not_found)

      expect(outsider.reload.name).not_to eq('Renamed')
      expect(other_account.users).to include(outsider)
    end

    it 'cannot bulk create agents' do
      post "#{agents_url}/bulk_create", params: { emails: ['bulk@example.com'] }, headers: headers

      expect(response).to have_http_status(:unauthorized)
    end
  end
end
