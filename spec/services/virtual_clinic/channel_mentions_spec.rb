require 'rails_helper'

RSpec.describe VirtualClinic::ChannelMentions do
  let(:account) { create(:account, virtual_clinic_enabled: true) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:channel) { create(:internal_chat_channel, account: account, name: 'recepcao') }
  let(:helena) do
    VirtualClinic::AgentProvisioner.ensure!(account)
    account.virtual_clinic_agents.find_by!(key: 'manager')
  end
  let(:luciano) { account.virtual_clinic_agents.find_by!(key: 'marketing') }

  def message_with(content, sender: admin, sender_agent: nil, in_channel: channel)
    create(:internal_chat_message, account: account, channel: in_channel, sender: sender, sender_agent: sender_agent, content: content)
  end

  before { channel.channel_agents.create!(agent: helena) }

  it 'calls only the mentioned teammates that are in the channel' do
    message = message_with('[@Helena](mention://agent/manager/Helena) e [@Luciano](mention://agent/marketing/Luciano), leads?')

    expect { described_class.new(message).perform }
      .to have_enqueued_job(VirtualClinic::ChannelAnswerJob).with(message.id, helena.id).exactly(:once)
    expect(VirtualClinic::ChannelAnswerJob).not_to have_been_enqueued.with(message.id, luciano.id)
  end

  it 'calls nobody without a mention, and @all does not call teammates' do
    expect { described_class.new(message_with('Bom dia, equipe')).perform }.not_to have_enqueued_job(VirtualClinic::ChannelAnswerJob)
    expect { described_class.new(message_with('@all reunião às 18h')).perform }.not_to have_enqueued_job(VirtualClinic::ChannelAnswerJob)
  end

  it 'never answers a message written by a teammate, even with a mention' do
    message = message_with('[@Helena](mention://agent/manager/Helena) veja isso', sender: nil, sender_agent: luciano)

    expect { described_class.new(message).perform }.not_to have_enqueued_job(VirtualClinic::ChannelAnswerJob)
  end

  it 'calls nobody on Free or without Auris Agents' do
    message = message_with('[@Helena](mention://agent/manager/Helena) leads?')
    allow(VirtualClinic::Plan).to receive(:allows?).and_return(false)

    expect { described_class.new(message).perform }.not_to have_enqueued_job(VirtualClinic::ChannelAnswerJob)
  end

  it 'is called when a person posts in the channel' do
    InternalChat::MessageCreateService.new(channel: channel, sender: admin,
                                           params: { content: '[@Helena](mention://agent/manager/Helena) leads?' }).perform

    expect(VirtualClinic::ChannelAnswerJob).to have_been_enqueued.with(kind_of(Integer), helena.id)
  end
end
