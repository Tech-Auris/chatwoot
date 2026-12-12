require 'rails_helper'

RSpec.describe 'Conversation visibility by access profile', type: :request do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:other_agent) { create(:user, account: account, role: :agent) }
  let(:contact) { create(:contact, account: account, name: 'Maria Paciente') }
  let!(:mine) { create(:conversation, account: account, inbox: inbox, assignee: agent, contact: contact) }
  let!(:unassigned) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let!(:others) { create(:conversation, account: account, inbox: inbox, assignee: other_agent, contact: contact) }
  let(:headers) { agent.create_new_auth_token }
  let(:base_path) { "/api/v1/accounts/#{account.id}" }

  before do
    create(:inbox_member, user: agent, inbox: inbox)
    profile = create(:access_profile, account: account, permissions: { 'conversations.view_others' => false })
    account.account_users.find_by(user: agent).update!(access_profile: profile)
  end

  it 'lists and counts only the conversations the profile shows' do
    get "#{base_path}/conversations", params: { assignee_type: 'all', status: 'open' }, headers: headers, as: :json

    expect(response.parsed_body['data']['payload'].pluck('id')).to contain_exactly(mine.display_id, unassigned.display_id)
    expect(response.parsed_body['data']['meta']).to include('all_count' => 2, 'mine_count' => 1, 'unassigned_count' => 1)
  end

  it 'filters within the same conversations' do
    post "#{base_path}/conversations/filter",
         params: { payload: [{ attribute_key: 'status', filter_operator: 'equal_to', values: ['open'], query_operator: nil }] },
         headers: headers, as: :json

    expect(response.parsed_body['payload'].pluck('id')).to contain_exactly(mine.display_id, unassigned.display_id)
  end

  it 'does not open the conversation of another agent by link' do
    get "#{base_path}/conversations/#{others.display_id}", headers: headers, as: :json
    expect(response).to have_http_status(:unauthorized)

    get "#{base_path}/conversations/#{others.display_id}/messages", headers: headers, as: :json
    expect(response).to have_http_status(:unauthorized)

    get "#{base_path}/conversations/#{unassigned.display_id}", headers: headers, as: :json
    expect(response).to have_http_status(:success)
  end

  it 'opens the conversation of another agent where the member was mentioned' do
    create(:mention, user: agent, conversation: others, account: account)

    get "#{base_path}/conversations/#{others.display_id}", headers: headers, as: :json

    expect(response).to have_http_status(:success)
  end

  it 'leaves the hidden conversations out of the global search' do
    get "#{base_path}/search/conversations", params: { q: 'Maria' }, headers: headers, as: :json

    expect(response.parsed_body['payload']['conversations'].pluck('id')).to contain_exactly(mine.display_id, unassigned.display_id)
  end

  it 'leaves the messages of hidden conversations out of the global search' do
    create(:message, conversation: others, account: account, inbox: inbox, content: 'retorno de exame')
    create(:message, conversation: mine, account: account, inbox: inbox, content: 'retorno de exame')

    get "#{base_path}/search/messages", params: { q: 'retorno' }, headers: headers, as: :json

    expect(response.parsed_body['payload']['messages'].pluck('conversation_id')).to eq([mine.display_id])
  end
end
