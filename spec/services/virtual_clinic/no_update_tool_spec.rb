require 'rails_helper'

RSpec.describe VirtualClinic::NoUpdateTool do
  let(:account) { create(:account) }
  let(:run) { VirtualClinicRoutineRun.create!(account: account, agent_key: 'manager', kind: :routine, prompt: 'Faltas') }

  it 'marks the run as having nothing new' do
    described_class.new(run).execute(motivo: 'Nenhuma falta ontem.')

    expect(run.reload.details).to include('no_update' => true, 'no_update_reason' => 'Nenhuma falta ontem.')
  end
end
