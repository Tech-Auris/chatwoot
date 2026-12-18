require 'rails_helper'

RSpec.describe VirtualClinic::RoutineEventJob do
  let(:account) { create(:account, virtual_clinic_enabled: true, mcp_enabled: true) }
  let(:owner) { create(:user, account: account, role: :administrator) }
  let!(:routine) do
    account.virtual_clinic_routines.create!(owner: owner, agent_key: 'secretary', prompt: 'Ofereça o horário vago',
                                            trigger_type: :event, event_key: 'appointment_cancelled')
  end
  let(:runner) { instance_double(VirtualClinic::RoutineRunner, perform: nil) }

  before do
    allow(VirtualClinic::Plan).to receive(:standard?).and_return(true)
    allow(VirtualClinic::RoutineRunner).to receive(:new).and_return(runner)
  end

  after { VirtualClinic::RoutineEvents.take(account, 'appointment_cancelled') }

  it 'runs the routine when a fictitious appointment is cancelled' do
    appointment = create(:appointment, account: account)

    appointment.update!(status: :canceled)
    described_class.perform_now(account.id, 'appointment_cancelled')

    expect(VirtualClinic::RoutineRunner).to have_received(:new)
      .with(routine, context: a_string_including('1', appointment.id.to_s)).once
    expect(runner).to have_received(:perform).once
  end

  it 'does not run when nothing happened in the window' do
    described_class.perform_now(account.id, 'appointment_cancelled')

    expect(VirtualClinic::RoutineRunner).not_to have_received(:new)
  end
end
