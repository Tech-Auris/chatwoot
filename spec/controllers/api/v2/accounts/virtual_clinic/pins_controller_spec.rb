require 'rails_helper'

RSpec.describe 'Virtual clinic pins API', type: :request do
  let(:account) { create(:account, virtual_clinic_enabled: true, mcp_enabled: true) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:url) { "/api/v2/accounts/#{account.id}/virtual_clinic/pins" }
  let(:message) do
    thread = VirtualClinicThread.create!(account: account, user: admin, persona: :manager)
    thread.messages.create!(role: :assistant, status: :done, content: 'x',
                            tool_calls: [{ 'name' => 'funil_resumo', 'arguments' => {} }],
                            attachments: [{ 'type' => 'line', 'title' => 'Leads', 'labels' => %w[a],
                                            'series' => [{ 'name' => 'L', 'data' => [1] }] }])
  end

  before do
    allow(Integrations::Openai::KeyValidator).to receive(:valid?).and_return(true)
    create(:integrations_hook, :openai, account: account)
  end

  it 'refuses on Free with plan_required' do
    allow(VirtualClinic::Plan).to receive(:standard?).and_return(false)
    post url, params: { message_id: message.id, chart_index: 0 }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:forbidden)
    expect(response.parsed_body['error']).to eq('plan_required')
  end

  context 'when the account is on Padrão' do
    before { allow(VirtualClinic::Plan).to receive(:standard?).and_return(true) }

    it 'pins a chart of an answer and lists it' do
      post url, params: { message_id: message.id, chart_index: 0 }, headers: admin.create_new_auth_token, as: :json
      get url, headers: admin.create_new_auth_token, as: :json

      expect(response.parsed_body['pins']).to contain_exactly(include('title' => 'Leads', 'chart_type' => 'line', 'tools' => ['funil_resumo']))
    end

    it 'does not pin a chart of somebody else' do
      other = create(:user, account: account, role: :administrator)

      post url, params: { message_id: message.id, chart_index: 0 }, headers: other.create_new_auth_token, as: :json

      expect(response).to have_http_status(:not_found)
    end

    it 'gives the fresh data of the card and unpins it' do
      pin = account.virtual_clinic_pins.create!(user: admin, **VirtualClinic::PinBuilder.new(message, 0).attributes)
      refresher = instance_double(VirtualClinic::PinRefresher, perform: { chart: { 'type' => 'line' } })
      allow(VirtualClinic::PinRefresher).to receive(:new).and_return(refresher)

      get "#{url}/#{pin.id}/data", headers: admin.create_new_auth_token, as: :json
      expect(response.parsed_body['chart']).to eq('type' => 'line')

      delete "#{url}/#{pin.id}", headers: admin.create_new_auth_token, as: :json
      expect(VirtualClinicPin.exists?(pin.id)).to be(false)
    end
  end
end
