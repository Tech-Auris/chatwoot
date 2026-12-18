require 'rails_helper'

RSpec.describe 'Internal chat channels: last message', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent, name: 'Ana Teste') }
  let(:url) { "/api/v1/accounts/#{account.id}/internal_chat/channels" }

  def channel_with_messages(name)
    channel = create(:internal_chat_channel, :public_channel, account: account, name: name)
    create(:internal_chat_message, account: account, channel: channel, sender: agent, content: 'primeira')
    channel
  end

  def queries_for_index
    count = 0
    counter = ->(*, payload) { count += 1 unless payload[:name] == 'SCHEMA' || payload[:cached] }
    ActiveSupport::Notifications.subscribed(counter, 'sql.active_record') { get url, headers: agent.create_new_auth_token, as: :json }
    count
  end

  it 'sends the sender, a short preview without markup and the time of the last top-level message' do
    channel = channel_with_messages('recepcao')
    last = create(:internal_chat_message, account: account, channel: channel, sender: agent,
                                          content: "Oi [@Bruno Exemplo](mention://user/1/Bruno) #{'a' * 100}")
    create(:internal_chat_message, account: account, channel: channel, sender: agent, content: 'resposta na thread', parent: last)

    get url, headers: agent.create_new_auth_token, as: :json

    body = response.parsed_body.find { |item| item['id'] == channel.id }
    expect(body['last_message']).to include('sender_name' => 'Ana Teste', 'created_at' => last.created_at.to_i)
    expect(body['last_message']['preview']).to start_with('Oi @Bruno Exemplo aaa')
    expect(body['last_message']['preview'].length).to eq(80)
  end

  it 'sends nothing for a channel without messages' do
    channel = create(:internal_chat_channel, :public_channel, account: account, name: 'vazio')

    get url, headers: agent.create_new_auth_token, as: :json

    expect(response.parsed_body.find { |item| item['id'] == channel.id }['last_message']).to be_nil
  end

  it 'loads the last messages without one query per channel' do
    2.times { |index| channel_with_messages("canal-#{index}") }
    agent.create_new_auth_token
    few = queries_for_index

    4.times { |index| channel_with_messages("outro-#{index}") }
    expect(queries_for_index).to eq(few)
  end
end
