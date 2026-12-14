require 'rails_helper'

RSpec.describe 'Super Admin field versions', type: :request do
  let(:super_admin) { create(:super_admin, name: 'Ana Souza') }
  let(:account) { create(:account) }
  let(:prompt) { create(:account_prompt, account: account, ai_prompt_system_message: 'Confirme nome e telefone.') }

  def history_path(record, field, **params)
    "/super_admin/field_versions?#{{ versionable_type: record.class.name, versionable_id: record.id, field: field, **params }.to_query}"
  end

  describe 'as a super admin' do
    before { sign_in(super_admin, scope: :super_admin) }

    it 'shows an empty history for a field never changed' do
      get history_path(prompt, 'ai_prompt_system_message')

      expect(response).to have_http_status(:ok)
      expect(response.body).to include('Nenhuma versão anterior guardada')
    end

    it 'links the history from the edit page with the number of versions' do
      prompt.update!(ai_prompt_system_message: 'Confirme nome e convênio.')

      get "/super_admin/account_prompts/#{prompt.id}/edit"

      expect(response.body).to include('Histórico de versões (1)')
    end

    it 'lists the versions newest first, with who changed them and what changed to the current text' do
      patch "/super_admin/account_prompts/#{prompt.id}", params: { account_prompt: { ai_prompt_system_message: 'Confirme nome e convênio.' } }
      prompt.update!(ai_prompt_system_message: 'Confirme nome completo e convênio.')

      get history_path(prompt, 'ai_prompt_system_message')

      body = response.body
      expect(body.index('Versão 2 (mais recente)')).to be < body.index('Versão 1')
      expect(body).to include('Operador: Ana Souza (pessoa)')
      expect(body).to include('Origem: tela')
      expect(body).to include('<ins>completo </ins>')

      oldest = prompt.field_versions.recent_first.last
      get history_path(prompt, 'ai_prompt_system_message', version_id: oldest.id)

      expect(response.body).to include('<ins>completo </ins>e <del>telefone.</del><ins>convênio.</ins>')
    end

    it 'escapes the texts in the diff' do
      prompt.update!(ai_prompt_system_message: '<script>alert(1)</script>')

      get history_path(prompt, 'ai_prompt_system_message')

      expect(response.body).not_to include('<script>alert(1)</script>')
      expect(response.body).to include('&lt;script&gt;alert(1)&lt;/script&gt;')
    end

    it 'shows the follow-up changes key by key' do
      account.update!(follow_up: { steps: [30] })
      account.update!(follow_up: { steps: [30, 60] })

      get history_path(account, 'follow_up')

      expect(response.body).to include('<strong>steps:</strong>')
    end

    it 'goes back to a version, keeping the replaced text as the newest version' do
      prompt.update!(ai_prompt_system_message: 'Texto ruim')
      version = prompt.field_versions.sole

      post "/super_admin/field_versions/#{version.id}/restore"

      expect(response).to redirect_to(history_path(prompt, 'ai_prompt_system_message').sub('/super_admin', 'http://www.example.com/super_admin'))
      expect(prompt.reload.ai_prompt_system_message).to eq('Confirme nome e telefone.')
      newest = prompt.field_versions.recent_first.first
      expect(newest).to have_attributes(value: 'Texto ruim', actor_id: super_admin.id, source: 'super_admin')
      expect(ActivityLog.last).to have_attributes(auditable_type: 'AccountPrompt', auditable_id: prompt.id, actor_id: super_admin.id,
                                                  source: 'super_admin')
    end

    it 'refreshes the n8n cache when going back to a scenario version' do
      scenario = create(:secretary_special_scenario, account: account, instrucao: 'Antiga')
      scenario.update!(instrucao: 'Nova')

      expect do
        post "/super_admin/field_versions/#{scenario.field_versions.sole.id}/restore"
      end.to have_enqueued_job(SecretarySpecialScenarios::RefreshCacheJob).with(account.id)
      expect(scenario.reload.instrucao).to eq('Antiga')
    end

    it 'goes back to an AI setup version' do
      account.update!(ai_config: { prompt_identity: 'Clara' })
      account.update!(ai_config: { prompt_identity: 'Bia' })

      post "/super_admin/field_versions/#{account.field_versions.sole.id}/restore"

      expect(account.reload.ai_config['prompt_identity']).to eq('Clara')
      expect(account.field_versions.recent_first.first.value['prompt_identity']).to eq('Bia')
    end

    it 'does not apply a version the current rules refuse' do
      confirmation = create(:secretary_confirmation, account: account)
      confirmation.update_columns(message: 'Olá {{nomee}}') # rubocop:disable Rails/SkipsModelValidations
      confirmation.update!(message: 'Olá {{nome}}')

      post "/super_admin/field_versions/#{confirmation.field_versions.sole.id}/restore"

      expect(flash[:error]).to include('Não foi possível voltar para esta versão')
      expect(confirmation.reload.message).to eq('Olá {{nome}}')
    end

    it 'refuses a field that is not versioned' do
      get history_path(prompt, 'name')

      expect(response).to have_http_status(:not_found)
    end
  end

  it 'refuses who is not a super admin' do
    prompt.update!(ai_prompt_system_message: 'Outro texto')
    user = create(:user, account: account, role: :administrator)
    sign_in(user, scope: :user)

    get history_path(prompt, 'ai_prompt_system_message')

    expect(response).to have_http_status(:redirect)
    expect(response.body).not_to include('telefone')
  end
end
