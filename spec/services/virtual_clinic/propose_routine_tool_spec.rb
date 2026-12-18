require 'rails_helper'

RSpec.describe VirtualClinic::ProposeRoutineTool do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account) }
  let(:thread) { VirtualClinicThread.create!(account: account, user: user, persona: 'manager') }
  let(:attachments) { [] }
  let(:tool) { described_class.new(thread: thread, persona: VirtualClinic::Persona.find!('manager', account: account), attachments: attachments) }

  it 'only proposes: a card with agent, time and what it does, nothing saved' do
    result = tool.call('o_que_fazer' => 'Resumo das faltas', 'tipo' => 'diaria', 'horario' => '08:00')

    expect(result).to eq(described_class::READY)
    expect(attachments.first).to include('type' => 'routine_proposal', 'agent_key' => 'manager', 'agent_name' => 'Helena',
                                         'prompt' => 'Resumo das faltas', 'schedule' => { 'kind' => 'daily', 'time' => '08:00' })
    expect(account.virtual_clinic_routines).to be_empty
  end

  it 'tells the model what is wrong' do
    expect(tool.call('o_que_fazer' => 'Resumo', 'tipo' => 'diaria', 'horario' => '8h')).to include(:error)
    expect(attachments).to be_empty
  end
end
