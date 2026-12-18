require 'rails_helper'

RSpec.describe VirtualClinic::RoomPost do
  let(:account) { create(:account, virtual_clinic_enabled: true, mcp_enabled: true) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:room) do
    VirtualClinicThread.create!(account: account, user: admin, kind: :room, name: 'Recepção').tap do |room|
      room.room_members.create!(user: admin)
      %w[manager secretary].each { |key| room.room_members.create!(agent_key: key) }
    end
  end

  def write(text, author: admin)
    described_class.new(room, author, text).perform
  end

  it 'has only Helena answer "@Helena …"' do
    expect { write('@Helena quantos leads hoje?') }.to have_enqueued_job(VirtualClinic::RoomAnswerJob).exactly(:once)

    expect(room.messages.assistant.pluck(:agent_key, :status)).to eq([%w[manager pending]])
    expect(room.messages.user.last).to have_attributes(author: admin, content: '@Helena quantos leads hoje?')
  end

  it 'keeps a message with no mention between the people' do
    expect { write('Bom dia, equipe') }.not_to have_enqueued_job(VirtualClinic::RoomAnswerJob)
    expect(room.messages.assistant).to be_empty
  end

  it 'ignores a teammate that is not in the room' do
    expect { write('@Luciano e as campanhas?') }.not_to have_enqueued_job(VirtualClinic::RoomAnswerJob)
  end

  it 'ignores a teammate the person who wrote may not talk to' do
    agent = create(:user, account: account, role: :agent)
    room.room_members.create!(user: agent)

    expect { write('@Helena e o faturamento?', author: agent) }.not_to have_enqueued_job(VirtualClinic::RoomAnswerJob)
  end

  it 'sends the message live to the people of the room' do
    expect { write('Oi') }.to have_enqueued_job(ActionCableBroadcastJob)
      .with([admin.pubsub_token], 'virtual_clinic.room.message', hash_including('room_id' => room.id, 'author' => admin.available_name))
  end
end
