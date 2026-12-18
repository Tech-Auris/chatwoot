require 'rails_helper'

RSpec.describe VirtualClinic::ChannelAnswer do
  let(:account) { create(:account, virtual_clinic_enabled: true, mcp_enabled: true) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:attendant) { create(:user, account: account, role: :agent) }
  let(:channel) { create(:internal_chat_channel, account: account, name: 'recepcao') }
  let(:helena) do
    VirtualClinic::AgentProvisioner.ensure!(account)
    account.virtual_clinic_agents.find_by!(key: 'manager')
  end
  let!(:question) do
    create(:internal_chat_message, account: account, channel: channel, sender: attendant, content: 'Chegaram muitos leads hoje')
    create(:internal_chat_message, account: account, channel: channel, sender: admin,
                                   content: '[@Helena](mention://agent/manager/Helena) quantos leads hoje?')
  end
  let(:seen) { {} }

  before do
    channel.channel_agents.create!(agent: helena)
    allow(VirtualClinic::AnswerService).to receive(:new) do |reply, delegated:|
      seen.merge!(user: reply.thread.user, persona: reply.thread.persona, kind: reply.thread.kind, delegated: delegated,
                  prompt: reply.thread.messages.first.content)
      instance_double(VirtualClinic::AnswerService, perform: reply.update!(status: :done, content: 'Hoje foram 12 leads.'))
    end
  end

  it 'answers in the channel as the teammate, with the profile of who wrote and the talk as data' do
    described_class.new(question, helena).perform

    reply = channel.messages.order(:id).last
    expect(reply).to have_attributes(sender_id: nil, sender_agent_id: helena.id, content: 'Hoje foram 12 leads.', parent_id: nil)
    expect(reply.sender_data).to include(name: 'Helena', is_ai: true, agent_key: 'manager')
    expect(seen).to include(user: admin, persona: 'manager', kind: 'channel', delegated: true)
    expect(seen[:prompt]).to include('canal "recepcao"', '<<<DADOS', 'Chegaram muitos leads hoje', '@Helena quantos leads hoje?')
    expect(seen[:prompt]).not_to include('mention://')
  end

  it 'keeps the work out of the person\'s own chats' do
    described_class.new(question, helena).perform

    thread = VirtualClinicThread.current_for(account: account, user: admin, persona: 'manager')
    expect(thread).to be_chat
    expect(thread.messages).to be_empty
  end

  it 'answers in the thread the mention came from' do
    root = create(:internal_chat_message, account: account, channel: channel, sender: attendant, content: 'Relatório da semana')
    in_thread = create(:internal_chat_message, account: account, channel: channel, sender: admin, parent: root,
                                               content: '[@Helena](mention://agent/manager/Helena) resume?')

    described_class.new(in_thread, helena).perform

    expect(channel.messages.order(:id).last).to have_attributes(sender_agent_id: helena.id, parent_id: root.id)
    expect(seen[:prompt]).to include('Relatório da semana')
  end

  it 'refuses a person whose access profile cannot talk to the teammate, without asking the model' do
    question.update!(sender: attendant)

    described_class.new(question, helena).perform

    expect(VirtualClinic::AnswerService).not_to have_received(:new)
    expect(channel.messages.order(:id).last).to have_attributes(sender_agent_id: helena.id, content: described_class::NO_ACCESS)
  end

  it 'does not answer when the teammate left the channel' do
    channel.channel_agents.destroy_all

    expect { described_class.new(question, helena).perform }.not_to(change { channel.messages.count })
  end

  it 'does not make another teammate answer, even when the answer mentions it' do
    allow(VirtualClinic::AnswerService).to receive(:new) do |reply, **|
      instance_double(VirtualClinic::AnswerService,
                      perform: reply.update!(status: :done, content: '[@Luciano](mention://agent/marketing/Luciano) veja isso'))
    end

    expect { described_class.new(question, helena).perform }.not_to have_enqueued_job(VirtualClinic::ChannelAnswerJob)
  end

  it 'shows the teammate typing and posts the answer live' do
    allow(Rails.configuration.dispatcher).to receive(:dispatch)

    described_class.new(question, helena).perform

    expect(Rails.configuration.dispatcher).to have_received(:dispatch).with('internal_chat.typing_on', anything, hash_including(channel: channel))
    expect(Rails.configuration.dispatcher).to have_received(:dispatch).with('internal_chat.message.created', anything, anything)
    expect(Rails.configuration.dispatcher).to have_received(:dispatch).with('internal_chat.typing_off', anything, hash_including(channel: channel))
  end
end
