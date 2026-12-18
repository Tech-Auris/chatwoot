require 'rails_helper'

RSpec.describe VirtualClinic::RoomAnswer do
  let(:account) { create(:account, virtual_clinic_enabled: true, mcp_enabled: true) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:room) { VirtualClinicThread.create!(account: account, user: admin, kind: :room, name: 'Recepção') }
  let(:question) { room.messages.create!(role: :user, status: :done, content: '@Helena quantos leads hoje?', author: admin) }
  let(:answer) { room.messages.create!(role: :assistant, status: :pending, agent_key: 'manager') }

  before do
    allow(Integrations::Openai::KeyValidator).to receive(:valid?).and_return(true)
    create(:integrations_hook, :openai, account: account)
    room.room_members.create!(user: admin)
  end

  it 'answers as the person who wrote, in a child thread, and copies the answer to the room' do
    seen = nil
    allow(VirtualClinic::AnswerService).to receive(:new) do |reply, delegated:|
      seen = [reply.thread.user, reply.thread.persona, delegated, reply.thread.messages.first.content]
      instance_double(VirtualClinic::AnswerService, perform: reply.update!(status: :done, content: 'Hoje foram 12 leads.'))
    end

    described_class.new(answer, question).perform

    expect(seen.first(3)).to eq([admin, 'manager', true])
    expect(seen.last).to include('sala "Recepção"', '<<<DADOS', '@Helena quantos leads hoje?')
    expect(answer.reload).to have_attributes(status: 'done', content: 'Hoje foram 12 leads.')
    expect(ActionCableBroadcastJob).to have_been_enqueued.with([admin.pubsub_token], 'virtual_clinic.room.updated', hash_including('id' => answer.id))
  end

  it 'does not answer when the person who wrote left the account' do
    account.account_users.find_by(user: admin).destroy!
    allow(VirtualClinic::AnswerService).to receive(:new)

    described_class.new(answer, question).perform

    expect(VirtualClinic::AnswerService).not_to have_received(:new)
    expect(answer.reload).to have_attributes(status: 'failed', content: described_class::NO_ACCESS)
  end
end
