require 'rails_helper'

RSpec.describe 'Restricted user and the patient data', type: :request do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:restricted) { create(:user, account: account, role: :agent) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account, name: 'Maria Silva', phone_number: '+5511987654321', email: 'maria@example.com') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, assignee: restricted) }
  let(:base_path) { "/api/v1/accounts/#{account.id}" }

  before do
    create(:inbox_member, user: restricted, inbox: inbox)
    create(:custom_attribute_definition, account: account, attribute_key: 'cpf', attribute_model: 'contact_attribute', sensitive: true)
    account.account_users.find_by(user: restricted).update!(
      access_profile: create(:access_profile, account: account, permissions: { 'contacts.view_pii' => false })
    )
  end

  def as(user)
    user.create_new_auth_token
  end

  describe 'contact show' do
    before { contact.update!(custom_attributes: { 'cpf' => '12345678900', 'plano' => 'ouro' }) }

    it 'masks the patient data for the restricted user' do
      get "#{base_path}/contacts/#{contact.id}", headers: as(restricted), as: :json

      expect(response.parsed_body['payload']).to include(
        'name' => 'Maria S.', 'phone_number' => '+55 •• •••••-4321', 'email' => 'm•••••@•••••',
        'custom_attributes' => { 'cpf' => '•••••', 'plano' => 'ouro' }
      )
    end

    it 'masks it too through the restricted user API token (MCP)' do
      get "#{base_path}/contacts/#{contact.id}", headers: { api_access_token: restricted.access_token.token }, as: :json

      expect(response.parsed_body['payload']).to include('name' => 'Maria S.', 'phone_number' => '+55 •• •••••-4321')
    end

    it 'keeps it complete for an agent without a profile and for an administrator, by session or API token' do
      [as(agent), as(admin), { api_access_token: admin.access_token.token }].each do |headers|
        get "#{base_path}/contacts/#{contact.id}", headers: headers, as: :json
        expect(response.parsed_body['payload']).to include('name' => 'Maria Silva', 'phone_number' => '+5511987654321')
      end
    end

    it 'keeps it complete for the AI user' do
      allow(Conversation).to receive(:ai_user_id).and_return(restricted.id)

      get "#{base_path}/contacts/#{contact.id}", headers: as(restricted), as: :json

      expect(response.parsed_body['payload']).to include('name' => 'Maria Silva')
    end
  end

  describe 'contact update' do
    it 'refuses the protected fields' do
      [{ name: 'Maria S.' }, { phone_number: '+5511900000000' }, { email: 'x@example.com' }, { custom_attributes: { cpf: '1' } }].each do |params|
        patch "#{base_path}/contacts/#{contact.id}", params: params, headers: as(restricted), as: :json
        expect(response).to have_http_status(:forbidden), params.inspect
      end
      delete "#{base_path}/contacts/#{contact.id}/avatar", headers: as(restricted), as: :json
      expect(response).to have_http_status(:forbidden)

      expect(contact.reload.name).to eq('Maria Silva')
    end

    it 'lets the restricted user change the rest' do
      patch "#{base_path}/contacts/#{contact.id}", params: { custom_attributes: { plano: 'prata' } }, headers: as(restricted), as: :json

      expect(response).to have_http_status(:success)
      expect(contact.reload.custom_attributes['plano']).to eq('prata')
    end
  end

  describe 'contact search' do
    before { contact }

    it 'finds the patient by the whole phone and returns it masked' do
      get "#{base_path}/contacts/search", params: { q: '11987654321' }, headers: as(restricted)

      expect(response.parsed_body['payload'].pluck('phone_number')).to eq(['+55 •• •••••-4321'])
    end

    it 'finds nothing with part of the phone or the e-mail' do
      %w[98765 4321 maria@].each do |query|
        get "#{base_path}/contacts/search", params: { q: query }, headers: as(restricted)
        expect(response.parsed_body['payload']).to be_empty, query
      end
    end

    it 'keeps partial search for an agent without a profile' do
      get "#{base_path}/contacts/search", params: { q: '98765' }, headers: as(agent)

      expect(response.parsed_body['payload'].size).to eq(1)
    end

    it 'applies the same rule to the global search' do
      get "#{base_path}/search/contacts", params: { q: '98765' }, headers: as(restricted)
      expect(response.parsed_body['payload']['contacts']).to be_empty

      get "#{base_path}/search/contacts", params: { q: '+55 11 98765-4321' }, headers: as(restricted)
      expect(response.parsed_body['payload']['contacts'].size).to eq(1)
    end
  end

  describe 'filters' do
    let(:payload) { [{ attribute_key: 'phone_number', filter_operator: 'contains', values: ['98765'], query_operator: nil }] }

    it 'refuses filtering contacts or conversations by the patient data' do
      post "#{base_path}/contacts/filter", params: { payload: payload }, headers: as(restricted), as: :json
      expect(response).to have_http_status(:unprocessable_entity)

      post "#{base_path}/contacts/filter", params: { payload: [payload.first.merge(attribute_key: 'cpf')] }, headers: as(restricted), as: :json
      expect(response).to have_http_status(:unprocessable_entity)

      post "#{base_path}/conversations/filter", params: { payload: [payload.first.merge(attribute_key: 'email')] }, headers: as(restricted), as: :json
      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'keeps them for an agent without a profile' do
      post "#{base_path}/contacts/filter", params: { payload: payload }, headers: as(agent), as: :json

      expect(response).to have_http_status(:success)
    end
  end

  it 'blocks the transcript by e-mail' do
    post "#{base_path}/conversations/#{conversation.display_id}/transcript", params: { email: 'a@example.com' }, headers: as(restricted), as: :json

    expect(response).to have_http_status(:forbidden)
  end
end
