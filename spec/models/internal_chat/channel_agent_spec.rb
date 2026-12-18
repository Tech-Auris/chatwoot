require 'rails_helper'

RSpec.describe InternalChat::ChannelAgent do
  let(:account) { create(:account, virtual_clinic_enabled: true) }
  let(:agent) { create(:virtual_clinic_agent, account: account) }

  it 'puts an agent of the same account in a channel once' do
    channel = create(:internal_chat_channel, account: account)
    channel.channel_agents.create!(agent: agent)

    expect(channel.channel_agents.build(agent: agent)).not_to be_valid
  end

  it 'never puts an agent in a direct message or in another account' do
    expect(create(:internal_chat_channel, :dm, account: account).channel_agents.build(agent: agent)).not_to be_valid
    expect(create(:internal_chat_channel).channel_agents.build(agent: agent)).not_to be_valid
  end
end
