require 'rails_helper'

RSpec.describe Agenda::StatusChangeService do
  let(:account) { create(:account, erp_enabled: true) }
  let(:conversation) { create(:conversation, account: account) }
  let(:appointment) { create(:appointment, account: account, conversation: conversation, scheduled_for: 1.day.from_now) }

  before do
    ['Agendado', 'Confirmado', 'No-Show', 'Comparecimento (ganho)', 'Perdido'].each { |name| create(:funnel_stage, name: name) }
  end

  def change(action, **)
    described_class.new(appointment: appointment, action: action, **).perform
  end

  {
    'confirm' => %w[confirmed Confirmado],
    'no_show' => %w[no_show No-Show],
    'attend' => ['attended', 'Comparecimento (ganho)']
  }.each do |action, (status, stage)|
    it "#{action} sets #{status} and moves the conversation to #{stage}" do
      change(action)

      expect(appointment.reload.status).to eq(status)
      expect(conversation.reload.funnel_stage.name).to eq(stage)
      expect(account.funnel_stage_changes.last).to have_attributes(new_stage: stage, source: 'agenda')
    end
  end

  it 'records the attendance time' do
    freeze_time { expect(change('attend').attended_at).to eq(Time.current) }
  end

  it 'cancels with the reason and does not move the funnel' do
    change('cancel', reason: 'Paciente viajou')

    expect(appointment.reload).to have_attributes(status: 'canceled', cancel_reason: 'Paciente viajou')
    expect(conversation.reload.funnel_stage).to be_nil
  end

  it 'refuses to cancel without a reason' do
    expect { change('cancel') }.to raise_error(Agenda::BookingService::Refused)
  end

  it 'marks the arrival without changing the status nor the funnel' do
    freeze_time do
      change('arrive')

      expect(appointment.reload).to have_attributes(status: 'scheduled', arrived_at: Time.current)
    end
    expect(conversation.reload.funnel_stage).to be_nil
  end

  it 'changes an appointment without a conversation' do
    appointment.update!(conversation: nil)

    expect(change('confirm').status).to eq('confirmed')
  end
end
