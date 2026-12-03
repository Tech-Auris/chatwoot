require 'rails_helper'

RSpec.describe 'Flow inbound webhook', type: :request do
  let(:account) { create(:account, locale: 'en') }
  let!(:inbox) { create(:inbox, account: account, channel: create(:channel_api, account: account)) }
  let!(:flow) do
    enable_flow_builder(account)
    published_flow(account: account, trigger: { type: 'webhook' }, settings: { default_inbox_id: inbox.id },
                   nodes: [{ id: 'n_msg', type: 'message',
                             data: { messages: [{ id: 'b', kind: 'text', content: 'Consulta {{trigger.data.dia}}' }] } },
                           { id: 'n_end', type: 'end' }],
                   edges: [%w[start out n_msg], %w[n_msg out n_end]])
  end

  after { Current.reset }

  it 'starts the flow for the contact, creating it and its conversation' do
    post "/webhooks/flows/#{flow.webhook_token}", params: { contact: { phone_number: '+5511999990000', name: 'Ana' }, data: { dia: '05/03' } },
                                                  as: :json
    expect(response).to have_http_status(:accepted)
    run_flow_jobs

    contact = account.contacts.find_by(phone_number: '+5511999990000')
    expect(contact.name).to eq('Ana')
    expect(contact.conversations.last.messages.outgoing.last.content).to eq('Consulta 05/03')
  end

  it 'answers 404 for an unknown token or a paused flow, and 422 without a contact key' do
    post '/webhooks/flows/nope', params: {}, as: :json
    expect(response).to have_http_status(:not_found)

    post "/webhooks/flows/#{flow.webhook_token}", params: { contact: { name: 'Sem chave' } }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    flow.update!(status: :paused)
    post "/webhooks/flows/#{flow.webhook_token}", params: { contact: { email: 'a@b.com' } }, as: :json
    expect(response).to have_http_status(:not_found)
  end
end
