require 'rails_helper'

RSpec.describe VirtualClinic::CorrectionLearner do
  let(:account) { create(:account, virtual_clinic_enabled: true) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:thread) { VirtualClinicThread.create!(account: account, user: user, persona: :manager) }
  let(:detector) { instance_double(VirtualClinic::CorrectionDetector) }
  let(:answer) do
    thread.messages.create!(role: :user, status: :done, content: 'Quantos leads entraram?')
    thread.messages.create!(role: :assistant, status: :done, content: 'Entraram 40 leads, contando os de retorno.')
    thread.messages.create!(role: :user, status: :done, content: 'Não é assim: nunca conte retorno como lead novo.')
    thread.messages.create!(role: :assistant, status: :done, content: 'Entendi.')
  end

  before do
    allow(Integrations::Openai::KeyValidator).to receive(:valid?).and_return(true)
    create(:integrations_hook, :openai, account: account)
    allow(VirtualClinic::CorrectionDetector).to receive(:new).and_return(detector)
  end

  def detects(kind, rule)
    allow(detector).to receive(:detect).and_return({ kind: kind, rule: rule })
  end

  it 'keeps the correction as a memory used in a new conversation' do
    detects('tarefa', 'Nunca conte paciente de retorno como lead novo.')

    described_class.new(answer).perform

    expect(account.virtual_clinic_memories.last).to have_attributes(origin: 'correction', scope: 'clinic', agent_key: 'manager')
    expect(detector).to have_received(:detect).with(previous: 'Entraram 40 leads, contando os de retorno.',
                                                    correction: 'Não é assim: nunca conte retorno como lead novo.')
    prompt = VirtualClinic::MemoryPrompt.for(account: account, user: user, agent_key: 'manager')
    expect(prompt).to include('Nunca conte paciente de retorno como lead novo.')
  end

  it 'never keeps a correction with patient data, nor its text in the audit' do
    detects('preferencia', 'Ligue para a Maria no (11) 98765-4321 antes de responder.')

    described_class.new(answer).perform

    expect(account.virtual_clinic_memories).to be_empty
    audit = account.virtual_clinic_audit_logs.last
    expect(audit).to have_attributes(action: 'memory_refused', refused: true)
    expect(audit.details.to_json).not_to include('98765')
  end

  context 'when the account is on Padrão' do
    before { allow(VirtualClinic::Plan).to receive(:standard?).and_return(true) }

    it 'turns a correction about a task into a new version of the clinic skill' do
      skill = account.virtual_clinic_skills.create!(origin: :clinic, key: 'leads', name: 'Leads', instructions: 'Conte os leads do funil.')
      VirtualClinic::AgentProvisioner.ensure!(account)
      account.virtual_clinic_agents.find_by(key: 'manager').skills << skill
      detects('tarefa', 'Nunca conte paciente de retorno como lead novo.')

      described_class.new(answer).perform

      expect(skill.reload).to have_attributes(version: 2, updated_by: user)
      expect(skill.instructions).to include('Nunca conte paciente de retorno como lead novo.')
      expect(account.virtual_clinic_audit_logs.find_by(action: 'skill_corrected')).to be_present
    end

    it 'never changes an Auris skill' do
      VirtualClinic::AgentProvisioner.ensure!(account)
      auris = VirtualClinicSkill.find_by(account_id: nil, key: VirtualClinic::SkillCatalog.key_for('manager'))
      detects('tarefa', 'Nunca conte paciente de retorno como lead novo.')

      expect { described_class.new(answer).perform }.not_to(change { auris.reload.version })
    end
  end
end
