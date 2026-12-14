require 'rails_helper'

RSpec.describe 'Super admin account records edits API', type: :request do
  let(:super_admin) { create(:super_admin, name: 'Agente Engenharia') }
  let(:headers) { { api_access_token: super_admin.access_token.token } }
  let(:account) { create(:account) }
  let(:base_url) { "/api/v1/super_admin/accounts/#{account.id}" }

  describe 'access' do
    it 'refuses users who are not super admins on every endpoint' do
      admin = create(:user, account: account, role: :administrator)
      erp_source = create(:erp_source, :with_fields)

      %w[prompts special_scenarios resources confirmations].each do |path|
        post "#{base_url}/#{path}", params: { dry_run: false }, headers: { api_access_token: admin.access_token.token }, as: :json
        expect(response).to have_http_status(:forbidden)
      end
      patch "#{base_url}/integrations/#{erp_source.id}", params: { config: { local_id: 2 }, dry_run: false },
                                                         headers: { api_access_token: admin.access_token.token }, as: :json
      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'prompts' do
    let!(:general) { create(:account_prompt, account: account, ai_prompt_system_message: 'Prompt geral') }

    it 'is a dry run unless dry_run is false' do
      patch "#{base_url}/prompts/#{general.id}", params: { prompt: { ai_prompt_system_message: 'Novo prompt' } }, headers: headers, as: :json

      expect(response.parsed_body).to eq('dry_run' => true, 'id' => general.id,
                                         'changes' => { 'ai_prompt_system_message' => ['Prompt geral', 'Novo prompt'] })
      expect(general.reload.ai_prompt_system_message).to eq('Prompt geral')
      expect(ActivityLog.where(source: 'api')).to be_empty
    end

    it 'saves with dry_run false and records the super admin without the prompt text' do
      patch "#{base_url}/prompts/#{general.id}", params: { prompt: { ai_prompt_system_message: 'Novo prompt' }, dry_run: false },
                                                 headers: headers, as: :json

      expect(general.reload.ai_prompt_system_message).to eq('Novo prompt')
      expect(ActivityLog.last).to have_attributes(account_id: account.id, source: 'api', actor_type: 'SuperAdmin', actor_id: super_admin.id,
                                                  auditable_type: 'AccountPrompt', action: 'update')
      expect(ActivityLog.last.audited_changes).to eq('ai_prompt_system_message' => [ActivityLog::FILTERED, ActivityLog::FILTERED])
    end

    it 'creates a specific prompt and refuses a second general one or an inbox of another account' do
      inbox = create(:inbox, account: account)

      post "#{base_url}/prompts", params: { prompt: { name: 'Específico 1', ai_prompt_system_message: 'Só WhatsApp', inbox_ids: [inbox.id] },
                                            dry_run: false }, headers: headers, as: :json
      expect(response).to have_http_status(:success)
      expect(account.account_prompts.find(response.parsed_body['id']).inbox_ids).to eq([inbox.id])

      post "#{base_url}/prompts", params: { prompt: { name: 'Outro geral', ai_prompt_system_message: 'x' }, dry_run: false }, headers: headers,
                                  as: :json
      expect(response).to have_http_status(:unprocessable_entity)

      post "#{base_url}/prompts", params: { prompt: { name: 'Fora', ai_prompt_system_message: 'x', inbox_ids: [create(:inbox).id] } },
                                  headers: headers, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(account.account_prompts.count).to eq(2)
    end
  end

  describe 'special scenarios' do
    it 'creates one, refreshing the n8n cache, and refuses a repeated name' do
      expect do
        post "#{base_url}/special_scenarios", params: { special_scenario: { name: 'Reembolso', situacao: 'Pede reembolso', instrucao: 'Explique' },
                                                        dry_run: false }, headers: headers, as: :json
      end.to have_enqueued_job(SecretarySpecialScenarios::RefreshCacheJob).with(account.id)

      expect(account.secretary_special_scenarios.pluck(:name)).to eq(['Reembolso'])
      expect(ActivityLog.last.audited_changes).to include('name' => [nil, 'Reembolso'], 'instrucao' => [ActivityLog::FILTERED, ActivityLog::FILTERED])

      post "#{base_url}/special_scenarios", params: { special_scenario: { name: 'reembolso ' } }, headers: headers, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'does not refresh the cache on a dry run' do
      scenario = create(:secretary_special_scenario, account: account, name: 'Reembolso')

      expect do
        patch "#{base_url}/special_scenarios/#{scenario.id}", params: { special_scenario: { gatilho: 'reembolso' } }, headers: headers, as: :json
      end.not_to have_enqueued_job(SecretarySpecialScenarios::RefreshCacheJob)
      expect(response.parsed_body['changes']).to eq('gatilho' => ['reembolso, nota fiscal', 'reembolso'])
    end
  end

  describe 'version history' do
    it 'keeps the previous prompt text as the agent, only when not a dry run' do
      prompt = create(:account_prompt, account: account, ai_prompt_system_message: 'Texto antigo')

      patch "#{base_url}/prompts/#{prompt.id}", params: { prompt: { ai_prompt_system_message: 'Texto novo' } }, headers: headers, as: :json
      expect(prompt.field_versions).to be_empty

      patch "#{base_url}/prompts/#{prompt.id}", params: { prompt: { ai_prompt_system_message: 'Texto novo' }, dry_run: false },
                                                headers: headers, as: :json

      expect(prompt.reload.ai_prompt_system_message).to eq('Texto novo')
      expect(prompt.field_versions.sole).to have_attributes(value: 'Texto antigo', source: 'api', actor_id: super_admin.id)
    end
  end

  describe 'resources' do
    it 'edits a resource of the account only' do
      resource = create(:secretary_resource, account: account, caption: 'Antiga')

      patch "#{base_url}/resources/#{resource.id}", params: { resource: { caption: 'Nova', idioma: 'en' }, dry_run: false }, headers: headers,
                                                    as: :json
      expect(resource.reload).to have_attributes(caption: 'Nova', idioma: 'en')

      other = create(:secretary_resource)
      patch "#{base_url}/resources/#{other.id}", params: { resource: { caption: 'Nova' }, dry_run: false }, headers: headers, as: :json
      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'confirmations' do
    let(:inbox) { create(:inbox, account: account) }

    it 'applies the Super Admin form checks' do
      post "#{base_url}/confirmations", params: { confirmation: { versao_workflow: '5.1', inbox_id: inbox.id, message: 'Oi {{nome}}, {{data}}' } },
                                        headers: headers, as: :json
      expect(response).to have_http_status(:unprocessable_entity)

      post "#{base_url}/confirmations", params: { confirmation: { versao_workflow: '5.1', inbox_id: create(:inbox).id, message: 'Oi {{nome}}' } },
                                        headers: headers, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(account.secretary_confirmations).to be_empty
    end

    it 'creates the reminders with dry_run false' do
      post "#{base_url}/confirmations", params: { confirmation: { versao_workflow: '5.1', inbox_id: inbox.id, message: 'Oi {{nome}}, {{dia}}' },
                                                  dry_run: false }, headers: headers, as: :json

      expect(response).to have_http_status(:success)
      expect(account.secretary_confirmations.sole).to have_attributes(inbox_id: inbox.id.to_s, message: 'Oi {{nome}}, {{dia}}')
      expect(ActivityLog.last.audited_changes['message']).to eq([ActivityLog::FILTERED, ActivityLog::FILTERED])
    end
  end

  describe 'integrations' do
    let(:integration) { create(:account_integration, account: account) }
    let(:url) { "#{base_url}/integrations/#{integration.erp_source_id}" }

    it 'changes non-secret keys, keeping the secrets and answering them masked' do
      patch url, params: { config: { local_id: '7' }, dry_run: false }, headers: headers, as: :json

      expect(response.parsed_body['changes']).to eq('local_id' => [1, 7])
      expect(integration.reload.config).to eq('access_token' => 'tok-1234567890', 'local_id' => 7)
      expect(ActivityLog.last).to have_attributes(source: 'api', actor_id: super_admin.id, auditable_type: 'AccountIntegration')
      expect(response.body).not_to include('tok-1234567890')
    end

    it 'refuses secret keys' do
      patch url, params: { config: { access_token: 'novo-token-secreto', local_id: 7 }, dry_run: false }, headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).not_to include('novo-token-secreto')
      expect(integration.reload.config['local_id']).to eq(1)
    end
  end
end
