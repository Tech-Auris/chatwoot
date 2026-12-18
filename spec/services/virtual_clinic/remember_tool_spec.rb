require 'rails_helper'

RSpec.describe VirtualClinic::RememberTool do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:thread) { VirtualClinicThread.create!(account: account, user: user, persona: 'manager') }
  let(:tool) { described_class.new(thread: thread, agent_key: 'manager') }

  it 'remembers a fact said in a conversation and uses it in a new one' do
    expect(tool.call('texto' => 'A meta do mês é 120 agendamentos.', 'escopo' => 'clinica')).to eq('Guardado.')

    prompt = VirtualClinic::MemoryPrompt.for(account: account, user: user, agent_key: 'secretary')
    expect(prompt).to include('A meta do mês é 120 agendamentos.')
    expect(account.virtual_clinic_audit_logs.last).to have_attributes(action: 'memory_saved', agent_key: 'manager')
  end

  it 'does not keep made-up patient data and logs the refusal' do
    result = tool.call('texto' => 'Maria Souza, CPF 123.456.789-09, falta muito.', 'escopo' => 'clinica')

    expect(result).to include(:error)
    expect(account.virtual_clinic_memories).to be_empty
    expect(account.virtual_clinic_audit_logs.refused.last.action).to eq('memory_refused')
  end

  it 'marks what it remembers as data, and drops what was deleted' do
    kept = account.virtual_clinic_memories.create!(text: 'Abrimos aos sábados.', scope: :clinic)
    account.virtual_clinic_memories.create!(text: 'Fechamos em janeiro.', scope: :clinic, deleted_at: Time.current)

    prompt = VirtualClinic::MemoryPrompt.for(account: account, user: user, agent_key: 'manager')

    expect(prompt).to include("[#{kept.id}] Abrimos aos sábados.", VirtualClinic::DataBlock::OPEN)
    expect(prompt).not_to include('Fechamos em janeiro.')
  end
end
