require 'rails_helper'

RSpec.describe VirtualClinic::StartTaskTool do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:thread) { VirtualClinicThread.create!(account: account, user: user, persona: :manager) }
  let(:persona) { VirtualClinic::Persona.find!('manager', account: account) }
  let(:tool) { described_class.new(thread: thread, persona: persona) }

  it 'starts a background task for the person and the teammate' do
    expect { tool.execute(pedido: 'Analise as faltas do trimestre') }.to have_enqueued_job(VirtualClinic::TaskRunJob)

    expect(account.virtual_clinic_routine_runs.last).to have_attributes(kind: 'task', status: 'running', agent_key: 'manager', user: user,
                                                                         prompt: 'Analise as faltas do trimestre')
  end

  it 'stops at the daily cap of the account' do
    with_modified_env AURIS_AGENTS_MAX_TASKS_PER_DAY: '1' do
      tool.execute(pedido: 'Primeira')

      expect(tool.execute(pedido: 'Segunda')).to eq(described_class::LIMIT)
      expect(account.virtual_clinic_routine_runs.task.count).to eq(1)
    end
  end
end
