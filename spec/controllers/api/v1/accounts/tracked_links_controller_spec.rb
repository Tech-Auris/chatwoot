require 'rails_helper'

RSpec.describe 'Tracked Links API', type: :request do
  let(:inbox) { create(:channel_whatsapp, sync_templates: false, validate_provider_config: false).inbox }
  let(:account) { inbox.account }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:base_url) { "/api/v1/accounts/#{account.id}/tracked_links" }

  describe 'GET /api/v1/accounts/{id}/tracked_links' do
    it 'refuses agents' do
      get base_url, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
    end

    it 'lists links with clicks and attributed conversations' do
      link = create(:tracked_link, inbox: inbox)
      create_list(:tracked_link_click, 2, tracked_link: link)
      create(:conversation, inbox: inbox, account: account,
                            additional_attributes: { 'campaign_referral' => { 'source_type' => 'tracked_link', 'source_id' => link.source_id } })

      get base_url, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      row = response.parsed_body['payload'].first
      expect(row).to include('id' => link.id, 'code' => link.code, 'clicks_count' => 2, 'conversations_count' => 1,
                             'inbox_name' => inbox.name, 'active' => true)
      expect(row['url']).to end_with("/w/#{link.slug}")
    end
  end

  describe 'POST /api/v1/accounts/{id}/tracked_links' do
    let(:params) do
      { name: 'GMN Unidade Centro', inbox_id: inbox.id, origem: 'Google Meu Negócio', campaign_name: 'Unidade Centro',
        message_text: 'Olá! Vi vocês no Google.' }
    end

    it 'creates a link with a slug and a code' do
      post base_url, headers: admin.create_new_auth_token, params: params, as: :json

      expect(response).to have_http_status(:success)
      link = account.tracked_links.last
      expect(link).to have_attributes(name: 'GMN Unidade Centro', origem: 'Google Meu Negócio', created_by_id: admin.id, active: true)
      expect(link.slug).to match(/\A[a-z2-7]{6}\z/)
      expect(link.code).to match(/\A[A-HJ-NP-Z2-9]{5}\z/)
    end

    it 'rejects an origem outside the list' do
      post base_url, headers: admin.create_new_auth_token, params: params.merge(origem: 'Landing page'), as: :json

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'rejects an inbox that is not WhatsApp' do
      api_inbox = create(:inbox, account: account)
      post base_url, headers: admin.create_new_auth_token, params: params.merge(inbox_id: api_inbox.id), as: :json

      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  describe 'PATCH and DELETE /api/v1/accounts/{id}/tracked_links/{id}' do
    let!(:link) { create(:tracked_link, inbox: inbox) }

    it 'updates the link keeping slug and code' do
      patch "#{base_url}/#{link.id}", headers: admin.create_new_auth_token, params: { campaign_name: 'Natal', slug: 'hacked' }, as: :json

      expect(response).to have_http_status(:success)
      expect(link.reload.campaign_name).to eq('Natal')
      expect(link.slug).not_to eq('hacked')
    end

    it 'deactivates instead of deleting' do
      delete "#{base_url}/#{link.id}", headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(link.reload.active).to be(false)
    end
  end
end
