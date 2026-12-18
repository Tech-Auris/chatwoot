require 'rails_helper'

RSpec.describe 'Internal Chat Channel Agents API', type: :request do
  let(:account) { create(:account, virtual_clinic_enabled: true) }
  let(:administrator) { create(:user, account: account, role: :administrator) }
  let(:attendant) { create(:user, account: account, role: :agent) }
  let(:channel) { create(:internal_chat_channel, :public_channel, account: account, name: 'recepcao') }
  let(:url) { "/api/v1/accounts/#{account.id}/internal_chat/channels/#{channel.id}/agents" }

  it 'lets an administrator add and remove an AI teammate, and members see it' do
    post url, params: { agent_key: 'manager' }, headers: administrator.create_new_auth_token, as: :json

    expect(response).to have_http_status(:created)
    expect(response.parsed_body).to include('agent_key' => 'manager', 'name' => 'Helena', 'is_ai' => true)
    expect(channel.channel_agents.last).to have_attributes(added_by_id: administrator.id)

    get url, headers: attendant.create_new_auth_token, as: :json
    expect(response.parsed_body.pluck('agent_key')).to eq(['manager'])

    delete "#{url}/manager", headers: administrator.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    expect(channel.channel_agents).to be_empty
  end

  it 'lets a channel admin add a teammate, but not a plain member' do
    create(:internal_chat_channel_member, channel: channel, user: attendant, role: :member)
    post url, params: { agent_key: 'manager' }, headers: attendant.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized)

    channel.channel_members.find_by(user: attendant).update!(role: :admin)
    post url, params: { agent_key: 'manager' }, headers: attendant.create_new_auth_token, as: :json
    expect(response).to have_http_status(:created)
  end

  it 'never puts a teammate in a direct message' do
    dm = create(:internal_chat_channel, :dm, account: account)
    create(:internal_chat_channel_member, channel: dm, user: administrator)

    post "/api/v1/accounts/#{account.id}/internal_chat/channels/#{dm.id}/agents", params: { agent_key: 'manager' },
                                                                                  headers: administrator.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unauthorized)
  end

  it 'refuses adding a teammate on Free with plan_required' do
    allow(VirtualClinic::Plan).to receive(:standard?).and_return(false)

    post url, params: { agent_key: 'manager' }, headers: administrator.create_new_auth_token, as: :json

    expect(response).to have_http_status(:forbidden)
    expect(response.parsed_body).to include('error' => 'plan_required', 'feature' => 'channel_agents')
  end

  it 'refuses a teammate the clinic turned off' do
    create(:virtual_clinic_agent, account: account, key: 'financeiro', enabled: false)

    post url, params: { agent_key: 'financeiro' }, headers: administrator.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'does not exist for accounts without Auris Agents' do
    account.update!(virtual_clinic_enabled: false)

    get url, headers: administrator.create_new_auth_token, as: :json

    expect(response).to have_http_status(:not_found)
  end
end
