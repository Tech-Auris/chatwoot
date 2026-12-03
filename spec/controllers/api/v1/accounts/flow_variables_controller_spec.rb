require 'rails_helper'

RSpec.describe 'Flow variables API', type: :request do
  let(:account) { create(:account, locale: 'en') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:headers) { admin.create_new_auth_token }
  let(:base) { "/api/v1/accounts/#{account.id}/flow_variables" }

  before { enable_flow_builder(account) }

  after { Current.reset }

  def json = response.parsed_body

  it 'creates, lists, edits and deletes the account variables' do
    post base, params: { key: 'link_agenda', value: 'https://agenda.exemplo' }, headers: headers, as: :json
    id = json['id']
    post base, params: { key: 'endereco', value: 'Rua A, 1' }, headers: headers, as: :json

    get base, headers: headers, as: :json
    expect(json['payload'].pluck('key')).to eq(%w[endereco link_agenda])

    patch "#{base}/#{id}", params: { value: 'https://nova.exemplo' }, headers: headers, as: :json
    expect(json).to include('key' => 'link_agenda', 'value' => 'https://nova.exemplo')

    delete "#{base}/#{id}", headers: headers, as: :json
    expect(account.flow_variables.pluck(:key)).to eq(['endereco'])
  end

  it 'rejects a repeated or invalid key' do
    account.flow_variables.create!(key: 'endereco', value: 'Rua A')

    post base, params: { key: 'endereco', value: 'Rua B' }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    post base, params: { key: 'com espaço', value: 'x' }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'never shows or changes another account variables' do
    other = create(:account)
    other.flow_variables.create!(key: 'segredo', value: 'outra conta')
    foreign = other.flow_variables.first

    get base, headers: headers, as: :json
    expect(json['payload']).to be_empty

    patch "#{base}/#{foreign.id}", params: { value: 'x' }, headers: headers, as: :json
    expect(response).to have_http_status(:not_found)
    delete "#{base}/#{foreign.id}", headers: headers, as: :json
    expect(response).to have_http_status(:not_found)
    expect(foreign.reload.value).to eq('outra conta')

    get "/api/v1/accounts/#{other.id}/flow_variables", headers: headers, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it 'is for administrators and managers only' do
    get base, headers: create(:user, account: account, role: :agent).create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized)
  end
end
