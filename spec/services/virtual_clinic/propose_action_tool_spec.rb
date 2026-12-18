require 'rails_helper'

RSpec.describe VirtualClinic::ProposeActionTool do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:conversation) { create(:conversation, account: account) }
  let(:thread) { VirtualClinicThread.create!(account: account, user: user, persona: :secretary) }
  let(:answer) { thread.messages.create!(role: :assistant, status: :pending) }
  let(:attachments) { [] }
  let(:tool) { described_class.new(action_key: 'agendar_mensagem', answer: answer, agent_key: 'secretary', attachments: attachments) }
  let(:arguments) do
    { conversa: conversation.display_id, texto: 'Lembrete da consulta', quando: 1.day.from_now.iso8601, motivo: 'Paciente pediu' }
  end

  it 'only creates a pending request with its card, and writes nothing' do
    expect(tool.execute(**arguments)).to eq(described_class::WAITING)

    pending = account.virtual_clinic_pending_actions.last
    expect(pending).to have_attributes(status: 'pending', user: user, message: answer, action_key: 'agendar_mensagem',
                                       reason: 'Paciente pediu')
    expect(attachments).to eq([{ 'type' => 'pending_action', 'id' => pending.id }])
    expect(conversation.scheduled_messages).to be_empty
    expect(account.virtual_clinic_audit_logs.last.action).to eq('action_requested')
  end

  it 'answers with what is wrong instead of saving it' do
    result = tool.execute(**arguments, quando: 'amanhã')

    expect(result[:error]).to be_present
    expect(account.virtual_clinic_pending_actions).to be_empty
  end

  it 'keeps only the fields of the action, even when the model sends more' do
    tool.execute(**arguments, account_id: 999, executar_agora: true)

    expect(account.virtual_clinic_pending_actions.last.params.keys).to match_array(%w[conversa texto quando])
  end
end
