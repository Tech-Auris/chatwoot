require 'rails_helper'

RSpec.describe 'Virtual clinic rooms API', type: :request do
  let(:account) { create(:account, virtual_clinic_enabled: true, mcp_enabled: true) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v2/accounts/#{account.id}/virtual_clinic/rooms" }

  before do
    allow(Integrations::Openai::KeyValidator).to receive(:valid?).and_return(true)
    create(:integrations_hook, :openai, account: account)
  end

  it 'refuses on Free with plan_required' do
    allow(VirtualClinic::Plan).to receive(:standard?).and_return(false)
    get url, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:forbidden)
    expect(response.parsed_body['error']).to eq('plan_required')
  end

  context 'when the account is on Padrão' do
    before { allow(VirtualClinic::Plan).to receive(:standard?).and_return(true) }

    def create_room(**params)
      post url, params: { name: 'Recepção', agent_keys: %w[manager unknown], **params }, headers: admin.create_new_auth_token, as: :json
      VirtualClinicThread.room.last
    end

    it 'creates a room with people and AI teammates, the creator included' do
      room = create_room(user_ids: [agent.id])

      expect(response.parsed_body).to include('name' => 'Recepção', 'agents' => ['manager'])
      expect(room.room_members.pluck(:user_id).compact).to contain_exactly(admin.id, agent.id)
    end

    it 'does not let an agent create a room' do
      post url, params: { name: 'Minha sala' }, headers: agent.create_new_auth_token, as: :json

      expect(VirtualClinicThread.room).to be_empty
    end

    it 'hides the room from a person who is not in it' do
      room = create_room

      get url, headers: agent.create_new_auth_token, as: :json
      expect(response.parsed_body['rooms']).to be_empty
      get "#{url}/#{room.id}", headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:not_found)
    end

    it 'posts a message and shows it in the room' do
      room = create_room

      post "#{url}/#{room.id}/messages", params: { content: 'Bom dia' }, headers: admin.create_new_auth_token, as: :json
      get "#{url}/#{room.id}", headers: admin.create_new_auth_token, as: :json

      expect(response.parsed_body['messages'].pluck('content', 'author')).to eq([['Bom dia', admin.available_name]])
    end
  end
end
