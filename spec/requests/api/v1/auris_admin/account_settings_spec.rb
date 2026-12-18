require 'rails_helper'

RSpec.describe 'Super admin account setup edits API', type: :request do
  let(:super_admin) { create(:super_admin, name: 'Agente Engenharia') }
  let(:headers) { { api_access_token: super_admin.access_token.token } }
  # An account from before the new-account defaults: no follow-up nor AI setup yet.
  let(:account) { create(:account).tap { |account| account.update_columns(settings: {}) } } # rubocop:disable Rails/SkipsModelValidations
  let(:follow_up_url) { "/api/v1/super_admin/accounts/#{account.id}/follow_up" }
  let(:ai_config_url) { "/api/v1/super_admin/accounts/#{account.id}/ai_config" }

  def oauth_headers_for(user)
    application = Doorkeeper::Application.create!(name: 'Claude', redirect_uri: 'https://claude.ai/api/mcp/auth_callback')
    token = Doorkeeper::AccessToken.create!(application: application, resource_owner_id: user.id, scopes: Oauth::McpAccess::SCOPE, expires_in: 1.hour)
    { api_access_token: token.plaintext_token }
  end

  describe 'access' do
    it 'refuses users who are not super admins' do
      admin = create(:user, account: account, role: :administrator)

      [follow_up_url, ai_config_url].each do |url|
        patch url, params: { follow_up: { steps: [30] }, ai_config: { bounce_seconds: 10 }, dry_run: false },
                   headers: { api_access_token: admin.access_token.token }, as: :json
        expect(response).to have_http_status(:forbidden)
      end
    end

    it "refuses the MCP OAuth token, which only reads, even a super admin's" do
      patch follow_up_url, params: { follow_up: { steps: [30] }, dry_run: false }, headers: oauth_headers_for(super_admin), as: :json

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body['error']).to eq('This token can only read data')
      expect(account.reload.follow_up).to be_nil
    end
  end

  describe 'PATCH /api/v1/super_admin/accounts/:id/follow_up' do
    before do
      account.update!(follow_up: { steps: [30, 120],
                                   end_flow: { enabled: true, wait_minutes: nil, summary_message: 'Resumo', escalation_message: nil } })
    end

    it 'is a dry run unless dry_run is false: answers the before and after, saving nothing' do
      patch follow_up_url, params: { follow_up: { steps: [15, 60, 240] } }, headers: headers, as: :json

      expect(response).to have_http_status(:success)
      expect(response.parsed_body).to eq('dry_run' => true, 'changes' => { 'steps' => [[30, 120], [15, 60, 240]] })
      expect(account.reload.follow_up['steps']).to eq([30, 120])
      expect(ActivityLog.where(source: 'api')).to be_empty
    end

    it 'saves with dry_run false, keeping the keys not sent, and records the super admin in the change history' do
      expect do
        patch follow_up_url, params: { follow_up: { end_flow: { wait_minutes: 90 } }, dry_run: false }, headers: headers, as: :json
      end.to change(ActivityLog, :count).by(1)

      expect(response.parsed_body['dry_run']).to be(false)
      expect(account.reload.follow_up).to eq('steps' => [30, 120],
                                             'end_flow' => { 'enabled' => true, 'wait_minutes' => 90, 'summary_message' => 'Resumo',
                                                             'escalation_message' => nil })
      expect(ActivityLog.last).to have_attributes(account_id: account.id, source: 'api', actor_type: 'SuperAdmin', actor_id: super_admin.id,
                                                  actor_label: 'Agente Engenharia', auditable_type: 'Account', action: 'update')
    end

    it 'keeps the previous follow-up in the version history as the agent, only when not a dry run' do
      patch follow_up_url, params: { follow_up: { steps: [15] } }, headers: headers, as: :json
      expect(account.field_versions).to be_empty

      patch follow_up_url, params: { follow_up: { steps: [15] }, dry_run: false }, headers: headers, as: :json

      expect(account.field_versions.sole).to have_attributes(field: 'follow_up', source: 'api', actor_id: super_admin.id,
                                                             actor_label: 'Agente Engenharia')
      expect(account.field_versions.sole.value['steps']).to eq([30, 120])
    end

    it 'stores what the Super Admin form stores for the same input' do
      form_account = create(:account)
      sign_in(super_admin, scope: :super_admin)
      put "/super_admin/accounts/#{form_account.id}",
          params: { account: { name: form_account.name },
                    follow_up: { steps: ['20', '', '90'],
                                 end_flow: { enabled: '1', wait_minutes: '45', summary_message: 'Resumo', escalation_message: '' } } }

      patch follow_up_url, params: { follow_up: { steps: [20, 90], end_flow: { enabled: true, wait_minutes: 45, summary_message: 'Resumo',
                                                                               escalation_message: '' } }, dry_run: false },
                           headers: headers, as: :json

      expect(account.reload.follow_up).to eq(form_account.reload.follow_up)
    end

    it 'refuses what the form refuses' do
      patch follow_up_url, params: { follow_up: { steps: [0] }, dry_run: false }, headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['errors']).to be_present
      expect(account.reload.follow_up['steps']).to eq([30, 120])
    end
  end

  describe 'PATCH /api/v1/super_admin/accounts/:id/ai_config' do
    it 'creates the AI setup with the same casting as the form and hides it from the clinic history' do
      patch ai_config_url, params: { ai_config: { prompt_identity: 'Você é Lia', bounce_seconds: '35', mensagens_fixas: ['Vim pelo anúncio', ''] },
                                     dry_run: false }, headers: headers, as: :json

      expect(response).to have_http_status(:success)
      expect(account.reload.ai_config).to include('prompt_identity' => 'Você é Lia', 'bounce_seconds' => 35, 'flag_audio_on_off' => true,
                                                  'mensagens_fixas' => ['Vim pelo anúncio'])
      expect(response.parsed_body['changes']).to include('prompt_identity' => [nil, 'Você é Lia'], 'bounce_seconds' => [nil, 35])
      expect(ActivityLog.last.audited_changes['settings'].last).to eq('ai_config' => ActivityLog::FILTERED)
    end

    it 'changes only the keys sent' do
      account.update!(ai_config: { prompt_identity: 'Você é Lia', bounce_seconds: 35 })

      patch ai_config_url, params: { ai_config: { bounce_seconds: 0 }, dry_run: false }, headers: headers, as: :json

      expect(response.parsed_body['changes']).to eq('bounce_seconds' => [35, 0])
      expect(account.reload.ai_config).to include('prompt_identity' => 'Você é Lia', 'bounce_seconds' => 0)
    end

    it 'leaves an account without the AI setup without it when only blanks and defaults are sent, like the form' do
      patch ai_config_url, params: { ai_config: { prompt_identity: '', flag_audio_on_off: true }, dry_run: false }, headers: headers, as: :json

      expect(response.parsed_body['changes']).to eq({})
      expect(account.reload.ai_config).to be_nil
    end
  end
end
