require 'rails_helper'

RSpec.describe FieldVersionable do
  let(:super_admin) { create(:super_admin, name: 'Ana Souza') }
  let(:account) { create(:account) }

  def as_super_admin(source: 'super_admin')
    Current.audit_actor = super_admin
    Current.audit_source = source
    yield
  ensure
    Current.reset
  end

  describe 'a text field' do
    let(:prompt) { create(:account_prompt, account: account, ai_prompt_system_message: 'Versão 1') }

    it 'keeps the previous value with the actor and source of the save' do
      as_super_admin { prompt.update!(ai_prompt_system_message: 'Versão 2') }

      version = prompt.field_versions.sole
      expect(version).to have_attributes(account_id: account.id, field: 'ai_prompt_system_message', value: 'Versão 1',
                                         actor_type: 'SuperAdmin', actor_id: super_admin.id, actor_label: 'Ana Souza', source: 'super_admin')
      expect(version.actor_kind).to eq('pessoa')
      expect(version.source_label).to eq('tela')
    end

    it 'keeps nothing when the field does not change' do
      prompt.update!(name: 'Principal')

      expect(prompt.field_versions).to be_empty
    end

    it 'keeps only the last 3 previous values' do
      (2..5).each { |n| prompt.update!(ai_prompt_system_message: "Versão #{n}") }

      expect(prompt.field_versions.recent_first.pluck(:value)).to eq(['Versão 4', 'Versão 3', 'Versão 2'])
    end

    it 'keeps each field of a record apart' do
      scenario = create(:secretary_special_scenario, account: account, situacao: 'S1', instrucao: 'I1')
      scenario.update!(situacao: 'S2', instrucao: 'I2')

      expect(scenario.field_versions.pluck(:field, :value)).to contain_exactly(%w[situacao S1], %w[instrucao I1])
    end

    it 'drops the versions with the record' do
      scenario = create(:secretary_special_scenario, account: account)
      scenario.update!(instrucao: 'Nova')

      expect { scenario.destroy! }.to change(FieldVersion, :count).by(-1)
    end

    it 'keeps the clinic change history without the text' do
      as_super_admin { prompt.update!(ai_prompt_system_message: 'Versão 2') }

      expect(ActivityLog.last.audited_changes).to eq('ai_prompt_system_message' => [ActivityLog::FILTERED, ActivityLog::FILTERED])
    end
  end

  describe 'the follow-up and AI setup of the account' do
    # An account from before the new-account defaults: no follow-up nor AI setup yet.
    before { account.update_columns(settings: {}) } # rubocop:disable Rails/SkipsModelValidations

    it 'keeps the whole previous object, as an agent when it comes from the MCP' do
      account.update!(follow_up: { steps: [30] })
      as_super_admin(source: 'api') { account.update!(follow_up: { steps: [30, 60] }) }

      version = account.field_versions.sole
      expect(version).to have_attributes(field: 'follow_up', value: { 'steps' => [30] }, source: 'api')
      expect(version.actor_kind).to eq('agente de IA')
      expect(version.source_label).to eq('MCP')
    end

    it 'keeps nothing when another setting changes' do
      account.update!(ai_config: { prompt_identity: 'Clara' })
      account.update!(follow_up: { steps: [30] })

      expect(account.field_versions).to be_empty
    end

    it 'keeps the AI setup once it existed' do
      account.update!(ai_config: { prompt_identity: 'Clara' })
      account.update!(ai_config: { prompt_identity: 'Bia' })

      expect(account.field_versions.sole.value).to include('prompt_identity' => 'Clara')
    end
  end
end
