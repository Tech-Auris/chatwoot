require 'rails_helper'

RSpec.describe 'Inbox WhatsApp calling API', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:manager) { create(:user, account: account, role: :manager) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:channel) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud',
                              validate_provider_config: false, sync_templates: false)
  end
  let(:provider_service) { instance_double(Whatsapp::Providers::WhatsappCloudService) }
  let(:webhook_setup) { instance_double(Whatsapp::WebhookSetupService, register_callback: true) }

  before do
    account.enable_features!('channel_voice')
    channel.update!(provider_config: channel.provider_config.merge('source' => 'embedded_signup', 'business_account_id' => 'waba_1'))
    allow(Whatsapp::Providers::WhatsappCloudService).to receive(:new).and_return(provider_service)
    allow(Whatsapp::WebhookSetupService).to receive(:new).and_return(webhook_setup)
  end

  describe 'POST /api/v1/accounts/:account_id/inboxes/:id/enable_whatsapp_calling' do
    it 'turns calling on at Meta and subscribes the calls webhook' do
      allow(provider_service).to receive(:update_calling_status).with('ENABLED').and_return(true)

      post "/api/v1/accounts/#{account.id}/inboxes/#{channel.inbox.id}/enable_whatsapp_calling",
           headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      expect(webhook_setup).to have_received(:register_callback)
      expect(channel.reload.voice_enabled?).to be true
    end

    it 'returns Meta error and keeps calling off when Meta refuses' do
      allow(provider_service).to receive(:update_calling_status).and_raise('Number not enrolled in the Calling API')

      post "/api/v1/accounts/#{account.id}/inboxes/#{channel.inbox.id}/enable_whatsapp_calling",
           headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to eq('Number not enrolled in the Calling API')
      expect(channel.reload.provider_config['calling_enabled']).to be_nil
    end

    it 'refuses an inbox that is not WhatsApp Cloud' do
      api_inbox = create(:inbox, account: account)

      post "/api/v1/accounts/#{account.id}/inboxes/#{api_inbox.id}/enable_whatsapp_calling",
           headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to eq(I18n.t('errors.whatsapp.calls.not_supported', locale: account.locale))
    end

    it 'lets a manager turn calling on' do
      allow(provider_service).to receive(:update_calling_status).with('ENABLED').and_return(true)

      post "/api/v1/accounts/#{account.id}/inboxes/#{channel.inbox.id}/enable_whatsapp_calling",
           headers: manager.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      expect(channel.reload.voice_enabled?).to be true
    end

    it 'is forbidden for agents' do
      post "/api/v1/accounts/#{account.id}/inboxes/#{channel.inbox.id}/enable_whatsapp_calling",
           headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'POST /api/v1/accounts/:account_id/inboxes/:id/disable_whatsapp_calling' do
    it 'turns calling off on the inbox' do
      channel.update!(provider_config: channel.provider_config.merge('calling_enabled' => true))

      post "/api/v1/accounts/#{account.id}/inboxes/#{channel.inbox.id}/disable_whatsapp_calling",
           headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      expect(channel.reload.voice_enabled?).to be false
    end

    it 'lets a manager turn calling off' do
      channel.update!(provider_config: channel.provider_config.merge('calling_enabled' => true))

      post "/api/v1/accounts/#{account.id}/inboxes/#{channel.inbox.id}/disable_whatsapp_calling",
           headers: manager.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      expect(channel.reload.voice_enabled?).to be false
    end
  end

  describe 'POST /api/v1/accounts/:account_id/inboxes/:id/set_inbound_calls' do
    it 'enables inbound calls without re-validating the provider config' do
      channel.update!(provider_config: channel.provider_config.merge('calling_enabled' => true, 'inbound_calls_enabled' => false))

      post "/api/v1/accounts/#{account.id}/inboxes/#{channel.inbox.id}/set_inbound_calls",
           headers: admin.create_new_auth_token, params: { inbound_calls_enabled: true }, as: :json

      expect(response).to have_http_status(:ok)
      expect(channel.reload.inbound_calls_enabled?).to be true
    end

    it 'lets a manager turn inbound calls off' do
      channel.update!(provider_config: channel.provider_config.merge('calling_enabled' => true))

      post "/api/v1/accounts/#{account.id}/inboxes/#{channel.inbox.id}/set_inbound_calls",
           headers: manager.create_new_auth_token, params: { inbound_calls_enabled: false }, as: :json

      expect(response).to have_http_status(:ok)
      expect(channel.reload.inbound_calls_enabled?).to be false
    end

    it 'is forbidden for agents' do
      post "/api/v1/accounts/#{account.id}/inboxes/#{channel.inbox.id}/set_inbound_calls",
           headers: agent.create_new_auth_token, params: { inbound_calls_enabled: false }, as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end
end
