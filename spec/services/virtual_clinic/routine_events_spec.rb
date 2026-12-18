require 'rails_helper'

RSpec.describe VirtualClinic::RoutineEvents do
  let(:account) { create(:account, virtual_clinic_enabled: true, mcp_enabled: true) }
  let(:owner) { create(:user, account: account, role: :administrator) }

  def event_routine(event_key = 'appointment_cancelled')
    account.virtual_clinic_routines.create!(owner: owner, agent_key: 'secretary', prompt: 'Ofereça o horário vago',
                                            trigger_type: :event, event_key: event_key)
  end

  before { allow(VirtualClinic::Plan).to receive(:standard?).and_return(true) }

  after do
    Redis::Alfred.delete(described_class.count_key(account, 'appointment_cancelled'))
    Redis::Alfred.delete(described_class.ids_key(account, 'appointment_cancelled'))
  end

  it 'groups ten equal events of the window into one run' do
    event_routine

    expect do
      10.times { |index| described_class.publish(account, 'appointment_cancelled', subject_id: index) }
    end.to have_enqueued_job(VirtualClinic::RoutineEventJob).with(account.id, 'appointment_cancelled').exactly(:once)

    batch = described_class.take(account, 'appointment_cancelled')
    expect(batch[:count]).to eq(10)
    expect(batch[:ids].size).to eq(10)
    expect(described_class.take(account, 'appointment_cancelled')[:count]).to eq(0)
  end

  it 'does nothing when no routine waits for the event' do
    event_routine('no_show')

    expect { described_class.publish(account, 'appointment_cancelled') }.not_to have_enqueued_job(VirtualClinic::RoutineEventJob)
  end

  it 'does nothing on the Free plan' do
    event_routine
    allow(VirtualClinic::Plan).to receive(:standard?).and_return(false)

    expect { described_class.publish(account, 'appointment_cancelled') }.not_to have_enqueued_job(VirtualClinic::RoutineEventJob)
  end
end
