require 'rails_helper'

RSpec.describe VirtualClinicListener do
  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:message) { create(:message, conversation: conversation, account: account, message_type: :outgoing, status: :failed) }

  def event(changes)
    Events::Base.new('message.updated', Time.zone.now, message: message, previous_changes: changes)
  end

  before { allow(VirtualClinic::RoutineEvents).to receive(:publish) }

  it 'publishes send_failed when an outgoing message fails' do
    described_class.instance.message_updated(event('status' => %w[sent failed]))

    expect(VirtualClinic::RoutineEvents).to have_received(:publish).with(account, 'send_failed', subject_id: conversation.display_id)
  end

  it 'ignores other changes of a failed message' do
    described_class.instance.message_updated(event('content' => %w[a b]))

    expect(VirtualClinic::RoutineEvents).not_to have_received(:publish)
  end
end
