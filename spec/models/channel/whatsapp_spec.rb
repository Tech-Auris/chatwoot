# frozen_string_literal: true

require 'rails_helper'
require Rails.root.join 'spec/models/concerns/reauthorizable_shared.rb'

RSpec.describe Channel::Whatsapp do
  describe 'concerns' do
    let(:channel) { create(:channel_whatsapp) }

    before do
      stub_request(:post, 'https://waba.360dialog.io/v1/configs/webhook')
      stub_request(:get, 'https://waba.360dialog.io/v1/configs/templates')
    end

    it_behaves_like 'reauthorizable'

    context 'when prompt_reauthorization!' do
      it 'calls channel notifier mail for whatsapp' do
        admin_mailer = double
        mailer_double = double

        expect(AdministratorNotifications::ChannelNotificationsMailer).to receive(:with).and_return(admin_mailer)
        expect(admin_mailer).to receive(:whatsapp_disconnect).with(channel.inbox).and_return(mailer_double)
        expect(mailer_double).to receive(:deliver_later)

        channel.prompt_reauthorization!
      end
    end
  end

  describe 'validate_provider_config' do
    let(:channel) do
      build(:channel_whatsapp, provider: 'whatsapp_cloud', account: create(:account),
                               provider_config: { 'api_key' => 'test_key', 'phone_number_id' => 'random_id', 'app_secret' => 'test_app_secret' })
    end

    it 'validates false when provider config is wrong' do
      stub_request(:get, 'https://graph.facebook.com/v22.0//message_templates?access_token=test_key').to_return(status: 401)
      expect(channel.save).to be(false)
    end

    it 'validates true when provider config is right' do
      stub_request(:get, %r{graph\.facebook\.com/v22\.0/me\?}).to_return(status: 200, body: { id: '1' }.to_json)
      stub_request(:get, %r{graph\.facebook\.com/v22\.0//message_templates\?access_token=test_key&fields=})
        .to_return(status: 200, body: { data: [] }.to_json, headers: { 'Content-Type' => 'application/json' })
      stub_request(:get, 'https://graph.facebook.com/v22.0//message_templates?access_token=test_key')
        .to_return(status: 200,
                   body: { data: [{
                     id: '123456789', name: 'test_template'
                   }] }.to_json)
      expect(channel.save).to be(true)
    end
  end

  describe 'webhook_verify_token' do
    before do
      # Stub webhook setup to prevent HTTP calls during channel creation
      setup_service = instance_double(Whatsapp::WebhookSetupService)
      allow(Whatsapp::WebhookSetupService).to receive(:new).and_return(setup_service)
      allow(setup_service).to receive(:perform)
    end

    it 'generates webhook_verify_token if not present' do
      channel = create(:channel_whatsapp,
                       provider_config: {
                         'webhook_verify_token' => nil,
                         'api_key' => 'test_key',
                         'business_account_id' => '123456789'
                       },
                       provider: 'whatsapp_cloud',
                       account: create(:account),
                       validate_provider_config: false,
                       sync_templates: false)

      expect(channel.provider_config['webhook_verify_token']).not_to be_nil
    end

    it 'does not generate webhook_verify_token if present' do
      channel = create(:channel_whatsapp,
                       provider: 'whatsapp_cloud',
                       provider_config: {
                         'webhook_verify_token' => '123',
                         'api_key' => 'test_key',
                         'business_account_id' => '123456789'
                       },
                       account: create(:account),
                       validate_provider_config: false,
                       sync_templates: false)

      expect(channel.provider_config['webhook_verify_token']).to eq '123'
    end

    %w[baileys zapi whatsapp_cloud].each do |provider|
      it "keeps the stored token when a #{provider} update leaves it out of provider_config" do
        channel = create(:channel_whatsapp, provider: provider, validate_provider_config: false, sync_templates: false)
        token = channel.provider_config['webhook_verify_token']

        channel.update!(provider_config: channel.provider_config.except('webhook_verify_token'))

        expect(channel.reload.provider_config['webhook_verify_token']).to eq(token)
      end
    end

    it 'keeps the stored token even when an update sends a different one' do
      channel = create(:channel_whatsapp, provider: 'baileys', validate_provider_config: false, sync_templates: false)
      token = channel.provider_config['webhook_verify_token']

      channel.update!(provider_config: channel.provider_config.merge('webhook_verify_token' => 'other'))

      expect(channel.reload.provider_config['webhook_verify_token']).to eq(token)
    end

    it 'keeps the stored Z-API token when a provider_config update sends another one' do
      channel = create(:channel_whatsapp, provider: 'zapi', validate_provider_config: false, sync_templates: false)
      stored = channel.provider_config['webhook_verify_token']

      channel.update!(provider_config: channel.provider_config.merge('webhook_verify_token' => 'stale', 'instance_id' => 'new_instance'))

      expect(channel.reload.provider_config).to include('webhook_verify_token' => stored, 'instance_id' => 'new_instance')
    end
  end

  describe 'app_secret' do
    let(:account) { create(:account) }
    let(:manual_config) { { 'api_key' => 'test_key', 'phone_number_id' => '123', 'business_account_id' => '456', 'source' => 'manual' } }

    before do
      allow(Whatsapp::WebhookSetupService).to receive(:new).and_return(instance_double(Whatsapp::WebhookSetupService, perform: nil))
    end

    it 'is required to create a manual whatsapp cloud channel' do
      channel = build(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', provider_config: manual_config)
      channel.define_singleton_method(:validate_provider_config) { nil }

      expect(channel.save).to be(false)
      expect(channel.errors[:provider_config]).to include('App secret is required')
    end

    it 'is not required to update an existing manual channel that has none' do
      channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', provider_config: manual_config,
                                          validate_provider_config: false, sync_templates: false)
      channel.update_columns(provider_config: channel.provider_config.except('app_secret')) # rubocop:disable Rails/SkipsModelValidations

      channel.reload.provider_config = channel.provider_config.merge('api_key' => 'new_key')
      channel.define_singleton_method(:validate_provider_config) { nil }

      expect(channel.save).to be(true)
    end

    it 'keeps the stored secret when an update leaves it out' do
      channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud',
                                          provider_config: manual_config.merge('app_secret' => 'secret'),
                                          validate_provider_config: false, sync_templates: false)

      channel.update!(provider_config: channel.provider_config.except('app_secret'))

      expect(channel.reload.provider_config['app_secret']).to eq('secret')
    end

    it 'drops the secret when the channel moves to embedded signup' do
      channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud',
                                          provider_config: manual_config.merge('app_secret' => 'secret'),
                                          validate_provider_config: false, sync_templates: false)

      channel.update!(provider_config: channel.provider_config.merge('source' => 'embedded_signup'))

      expect(channel.reload.provider_config).not_to have_key('app_secret')
    end
  end

  describe 'webhook setup after creation' do
    let(:account) { create(:account) }
    let(:webhook_service) { instance_double(Whatsapp::WebhookSetupService) }

    before do
      allow(Whatsapp::WebhookSetupService).to receive(:new).and_return(webhook_service)
      allow(webhook_service).to receive(:perform)
    end

    context 'when channel is created through embedded signup' do
      it 'does not raise error if webhook setup fails' do
        allow(webhook_service).to receive(:perform).and_raise(StandardError, 'Webhook error')

        expect do
          create(:channel_whatsapp,
                 account: account,
                 provider: 'whatsapp_cloud',
                 provider_config: {
                   'source' => 'embedded_signup',
                   'business_account_id' => 'test_waba_id',
                   'api_key' => 'test_access_token'
                 },
                 validate_provider_config: false,
                 sync_templates: false)
        end.not_to raise_error
      end
    end

    context 'when channel is created through manual setup' do
      it 'setups webhooks via after_commit callback' do
        expect(Whatsapp::WebhookSetupService).to receive(:new).and_return(webhook_service)
        expect(webhook_service).to receive(:perform)

        # Explicitly set source to nil to test manual setup behavior (not embedded_signup)
        create(:channel_whatsapp,
               account: account,
               provider: 'whatsapp_cloud',
               provider_config: {
                 'business_account_id' => 'test_waba_id',
                 'api_key' => 'test_access_token',
                 'source' => nil
               },
               validate_provider_config: false,
               sync_templates: false)
      end
    end

    context 'when channel is created with different provider' do
      it 'does not setup webhooks for 360dialog provider' do
        expect(Whatsapp::WebhookSetupService).not_to receive(:new)

        create(:channel_whatsapp,
               account: account,
               provider: 'default',
               provider_config: {
                 'source' => 'embedded_signup',
                 'api_key' => 'test_360dialog_key'
               },
               validate_provider_config: false,
               sync_templates: false)
      end
    end
  end

  describe '#setup_webhooks reauthorization' do
    let(:channel) do
      create(:channel_whatsapp, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false,
                                provider_config: { 'source' => 'embedded_signup', 'api_key' => 'token',
                                                   'business_account_id' => 'waba', 'phone_number_id' => 'phone' })
    end
    let(:subscribe_request) { stub_request(:post, %r{graph\.facebook\.com/.*/subscribed_apps}) }

    def meta_error(code, subcode = nil)
      { status: 400, headers: { 'Content-Type' => 'application/json' },
        body: { error: { message: 'refused', code: code, error_subcode: subcode }.compact }.to_json }
    end

    before do
      stub_request(:get, /graph\.facebook\.com/).to_return(
        status: 200, headers: { 'Content-Type' => 'application/json' },
        body: { code_verification_status: 'VERIFIED', platform_type: 'CLOUD_API', throughput: { level: 'STANDARD' } }.to_json
      )
    end

    it 'does not prompt reauthorization when Meta times out' do
      subscribe_request.to_timeout

      channel.setup_webhooks

      expect(channel.reauthorization_required?).to be(false)
    end

    it 'does not prompt reauthorization on a Meta 5xx' do
      subscribe_request.to_return(status: 503, body: 'Service Unavailable')

      channel.setup_webhooks

      expect(channel.reauthorization_required?).to be(false)
    end

    it 'does not prompt reauthorization on an error that is not about the credentials' do
      subscribe_request.to_return(meta_error(200))

      channel.setup_webhooks

      expect(channel.reauthorization_required?).to be(false)
    end

    it 'prompts reauthorization when the token was revoked (190)' do
      subscribe_request.to_return(meta_error(190))

      channel.setup_webhooks

      expect(channel.reauthorization_required?).to be(true)
    end

    it 'prompts reauthorization when the WABA was dropped from the token (100/33)' do
      subscribe_request.to_return(meta_error(100, 33))

      channel.setup_webhooks

      expect(channel.reauthorization_required?).to be(true)
    end

    it 'prompts reauthorization when a credential is missing' do
      channel.provider_config['api_key'] = ''

      channel.setup_webhooks

      expect(channel.reauthorization_required?).to be(true)
    end
  end

  describe '#teardown_webhooks' do
    let(:account) { create(:account) }

    context 'when channel is whatsapp_cloud with embedded_signup' do
      it 'calls WebhookTeardownService on destroy' do
        # Mock the setup service to prevent HTTP calls during creation
        setup_service = instance_double(Whatsapp::WebhookSetupService)
        allow(Whatsapp::WebhookSetupService).to receive(:new).and_return(setup_service)
        allow(setup_service).to receive(:perform)

        channel = create(:channel_whatsapp,
                         account: account,
                         provider: 'whatsapp_cloud',
                         provider_config: {
                           'source' => 'embedded_signup',
                           'business_account_id' => 'test_waba_id',
                           'api_key' => 'test_access_token',
                           'phone_number_id' => '123456789'
                         },
                         validate_provider_config: false,
                         sync_templates: false)

        teardown_service = instance_double(Whatsapp::WebhookTeardownService)
        allow(Whatsapp::WebhookTeardownService).to receive(:new).with(channel).and_return(teardown_service)
        allow(teardown_service).to receive(:perform)

        channel.destroy!

        expect(Whatsapp::WebhookTeardownService).to have_received(:new).with(channel)
        expect(teardown_service).to have_received(:perform)
      end
    end

    context 'when channel is not embedded_signup' do
      it 'calls WebhookTeardownService on destroy' do
        # Mock the setup service to prevent HTTP calls during creation
        setup_service = instance_double(Whatsapp::WebhookSetupService)
        allow(Whatsapp::WebhookSetupService).to receive(:new).and_return(setup_service)
        allow(setup_service).to receive(:perform)

        channel = create(:channel_whatsapp,
                         account: account,
                         provider: 'whatsapp_cloud',
                         provider_config: {
                           'business_account_id' => 'test_waba_id',
                           'api_key' => 'test_access_token'
                         },
                         validate_provider_config: false,
                         sync_templates: false)

        teardown_service = instance_double(Whatsapp::WebhookTeardownService)
        allow(Whatsapp::WebhookTeardownService).to receive(:new).with(channel).and_return(teardown_service)
        allow(teardown_service).to receive(:perform)

        channel.destroy!

        expect(teardown_service).to have_received(:perform)
      end
    end
  end

  describe '#toggle_typing_status' do
    let(:channel) { create(:channel_whatsapp, provider: 'baileys', validate_provider_config: false, sync_templates: false) }
    let(:conversation) { create(:conversation) }

    it 'calls provider service method' do
      message = create(:message, conversation: conversation)
      provider_double = instance_double(Whatsapp::Providers::WhatsappBaileysService, toggle_typing_status: nil)
      allow(provider_double).to receive(:toggle_typing_status)
        .with(Events::Types::CONVERSATION_TYPING_ON, recipient_id: conversation.contact.identifier, last_message: message)
      allow(Whatsapp::Providers::WhatsappBaileysService).to receive(:new)
        .with(whatsapp_channel: channel)
        .and_return(provider_double)

      channel.toggle_typing_status(Events::Types::CONVERSATION_TYPING_ON, conversation: conversation)

      expect(provider_double).to have_received(:toggle_typing_status)
    end

    it 'does not call method if provider service does not implement it' do
      channel = create(:channel_whatsapp, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
      provider_double = instance_double(Whatsapp::Providers::WhatsappCloudService)
      allow(Whatsapp::Providers::WhatsappCloudService).to receive(:new)
        .with(whatsapp_channel: channel)
        .and_return(provider_double)

      expect do
        channel.toggle_typing_status(Events::Types::CONVERSATION_TYPING_ON, conversation: conversation)
      end.not_to raise_error
    end
  end

  describe '#update_presence' do
    let(:channel) { create(:channel_whatsapp, provider: 'baileys', validate_provider_config: false, sync_templates: false) }

    it 'calls provider service method' do
      provider_double = instance_double(Whatsapp::Providers::WhatsappBaileysService, update_presence: nil)
      allow(provider_double).to receive(:update_presence).with('online')
      allow(Whatsapp::Providers::WhatsappBaileysService).to receive(:new)
        .with(whatsapp_channel: channel)
        .and_return(provider_double)

      channel.update_presence('online')

      expect(provider_double).to have_received(:update_presence)
    end

    it 'does not call method if provider service does not implement it' do
      channel = create(:channel_whatsapp, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
      provider_double = instance_double(Whatsapp::Providers::WhatsappCloudService)
      allow(Whatsapp::Providers::WhatsappCloudService).to receive(:new)
        .with(whatsapp_channel: channel)
        .and_return(provider_double)

      expect do
        channel.update_presence('online')
      end.not_to raise_error
    end
  end

  describe '#read_messages' do
    let(:channel) do
      create(:channel_whatsapp, provider: 'baileys', provider_config: { mark_as_read: true }, validate_provider_config: false, sync_templates: false)
    end
    let(:conversation) { create(:conversation) }
    let(:message) { create(:message, conversation: conversation) }

    it 'calls provider service method' do
      provider_double = instance_double(Whatsapp::Providers::WhatsappBaileysService, read_messages: nil)
      allow(provider_double).to receive(:read_messages).with([message], recipient_id: conversation.contact.identifier)
      allow(Whatsapp::Providers::WhatsappBaileysService).to receive(:new)
        .with(whatsapp_channel: channel)
        .and_return(provider_double)

      channel.read_messages([message], conversation: conversation)

      expect(provider_double).to have_received(:read_messages)
    end

    it 'call method when the provider config mark_as_read is nil' do
      channel.update!(provider_config: {})
      provider_double = instance_double(Whatsapp::Providers::WhatsappBaileysService, read_messages: nil)
      allow(provider_double).to receive(:read_messages).with([message], recipient_id: conversation.contact.identifier)
      allow(Whatsapp::Providers::WhatsappBaileysService).to receive(:new)
        .with(whatsapp_channel: channel)
        .and_return(provider_double)

      channel.read_messages([message], conversation: conversation)

      expect(provider_double).to have_received(:read_messages)
    end

    it 'does not call method if provider service does not implement it' do
      channel.update!(provider: 'default')

      expect do
        channel.read_messages([message], conversation: conversation)
      end.not_to raise_error
    end

    it 'does not call method if provider config mark_as_read is false' do
      channel.update!(provider_config: { mark_as_read: false })

      expect do
        channel.read_messages([message], conversation: conversation)
      end.not_to raise_error
    end
  end

  describe '#unread_conversation' do
    let(:channel) { create(:channel_whatsapp, provider: 'baileys', validate_provider_config: false, sync_templates: false) }
    let(:conversation) { create(:conversation) }

    it 'calls provider service method' do
      message = create(:message, conversation: conversation, message_type: 'incoming')
      provider_double = instance_double(Whatsapp::Providers::WhatsappBaileysService, unread_message: nil)
      allow(Whatsapp::Providers::WhatsappBaileysService).to receive(:new).with(whatsapp_channel: channel).and_return(provider_double)
      allow(provider_double).to receive(:unread_message).with(conversation.contact.phone_number, [message])

      channel.unread_conversation(conversation)

      expect(provider_double).to have_received(:unread_message)
    end

    it 'does not call method if provider service does not implement it' do
      # NOTE: This message ensures that there are messages but the provider does not implement the method.
      create(:message, conversation: conversation, message_type: 'incoming')

      provider_double = instance_double(Whatsapp::Providers::WhatsappBaileysService)
      allow(Whatsapp::Providers::WhatsappBaileysService).to receive(:new).with(whatsapp_channel: channel).and_return(provider_double)

      expect do
        channel.unread_conversation(conversation)
      end
        .not_to raise_error
    end

    it 'does not call method if there are no messages' do
      provider_double = instance_double(Whatsapp::Providers::WhatsappBaileysService, unread_message: nil)
      allow(Whatsapp::Providers::WhatsappBaileysService).to receive(:new).with(whatsapp_channel: channel).and_return(provider_double)
      allow(provider_double).to receive(:unread_message)

      channel.unread_conversation(conversation)

      expect(provider_double).not_to have_received(:unread_message)
    end
  end

  describe '#received_messages' do
    let(:channel) { create(:channel_whatsapp, provider: 'baileys', validate_provider_config: false, sync_templates: false) }
    let(:conversation) { create(:conversation) }
    let(:messages) { [create(:message, conversation: conversation)] }

    it 'calls provider service method' do
      provider_double = instance_double(Whatsapp::Providers::WhatsappBaileysService, received_messages: nil)
      allow(provider_double).to receive(:received_messages).with(conversation.contact.identifier, messages)
      allow(Whatsapp::Providers::WhatsappBaileysService).to receive(:new)
        .with(whatsapp_channel: channel)
        .and_return(provider_double)

      channel.received_messages(messages, conversation)

      expect(provider_double).to have_received(:received_messages)
    end

    it 'does not call method if provider service does not implement it' do
      channel.update!(provider: 'whatsapp_cloud', provider_config: channel.provider_config.merge('app_secret' => 'test_app_secret'))

      expect do
        channel.received_messages(messages, conversation)
      end.not_to raise_error
    end
  end

  describe '#on_whatsapp' do
    let(:channel) { create(:channel_whatsapp, provider: 'baileys', validate_provider_config: false, sync_templates: false) }
    let(:conversation) { create(:conversation) }
    let(:phone_number) { '+123456789' }

    it 'calls provider service method' do
      provider_double = instance_double(Whatsapp::Providers::WhatsappBaileysService, on_whatsapp: nil)
      allow(provider_double).to receive(:on_whatsapp).with(phone_number)
      allow(Whatsapp::Providers::WhatsappBaileysService).to receive(:new)
        .with(whatsapp_channel: channel)
        .and_return(provider_double)

      channel.on_whatsapp(phone_number)

      expect(provider_double).to have_received(:on_whatsapp)
    end

    it 'does not call method if provider service does not implement it' do
      channel.update!(provider: 'whatsapp_cloud', provider_config: channel.provider_config.merge('app_secret' => 'test_app_secret'))

      expect do
        channel.on_whatsapp(phone_number)
      end.not_to raise_error
    end
  end

  describe '#delete_message' do
    let(:channel) { create(:channel_whatsapp, provider: 'baileys', validate_provider_config: false, sync_templates: false) }
    let(:contact) { create(:contact, identifier: '+551187654321') }
    let(:contact_inbox) { create(:contact_inbox, inbox: channel.inbox, contact: contact) }
    let(:conversation) { create(:conversation, inbox: channel.inbox, contact: contact, contact_inbox: contact_inbox) }
    let(:message) { create(:message, conversation: conversation, inbox: channel.inbox, source_id: 'msg_123', message_type: :outgoing) }

    it 'calls provider service delete_message method for baileys' do
      provider_double = instance_double(Whatsapp::Providers::WhatsappBaileysService, delete_message: true)
      allow(Whatsapp::Providers::WhatsappBaileysService).to receive(:new)
        .with(whatsapp_channel: channel)
        .and_return(provider_double)

      channel.delete_message(message, conversation: conversation)

      expect(provider_double).to have_received(:delete_message).with(contact.identifier, message)
    end

    it 'calls provider service delete_message method for zapi with phone_number' do
      contact.update!(phone_number: '+551199999999')
      channel.update!(provider: 'zapi')
      provider_double = instance_double(Whatsapp::Providers::WhatsappZapiService, delete_message: true)
      allow(Whatsapp::Providers::WhatsappZapiService).to receive(:new)
        .with(whatsapp_channel: channel)
        .and_return(provider_double)

      channel.delete_message(message, conversation: conversation)

      expect(provider_double).to have_received(:delete_message).with(contact.phone_number, message)
    end

    it 'calls provider service delete_message method for zapi falling back to identifier when phone_number is blank' do
      channel.update!(provider: 'zapi')
      provider_double = instance_double(Whatsapp::Providers::WhatsappZapiService, delete_message: true)
      allow(Whatsapp::Providers::WhatsappZapiService).to receive(:new)
        .with(whatsapp_channel: channel)
        .and_return(provider_double)

      channel.delete_message(message, conversation: conversation)

      expect(provider_double).to have_received(:delete_message).with(contact.identifier, message)
    end

    it 'does not call method if provider service does not implement it' do
      channel.update!(provider: 'whatsapp_cloud', provider_config: channel.provider_config.merge('app_secret' => 'test_app_secret'))

      expect do
        channel.delete_message(message, conversation: conversation)
      end.not_to raise_error
    end
  end

  describe 'callbacks' do
    describe '#disconnect_channel_provider' do
      context 'when provider implements the method' do
        let(:channel) { create(:channel_whatsapp, provider: 'baileys', validate_provider_config: false, sync_templates: false) }
        let(:disconnect_url) { "#{channel.provider_config['provider_url']}/connections/#{channel.phone_number}" }

        it 'destroys the channel on successful disconnect' do
          stub_request(:delete, disconnect_url).to_return(status: 200)

          channel.destroy!

          expect(channel).to be_destroyed
        end

        it 'destroys the channel on failure to disconnect' do
          stub_request(:delete, disconnect_url).to_return(status: 404, body: 'error message')
          # NOTE: On failure, `setup_channel_provider` is called, so we re-stub to avoid errors
          stub_request(:post, disconnect_url).to_return(status: 200)

          channel.destroy!

          expect(channel).to be_destroyed
        end
      end

      context 'when provider does not implement the method' do
        let(:channel) { create(:channel_whatsapp, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false) }

        before do
          stub_request(:delete, "https://graph.facebook.com/v22.0/#{channel.provider_config['business_account_id']}/subscribed_apps")
            .to_return(status: 200, body: '', headers: {})
        end

        it 'does not invoke callback' do
          expect(channel).not_to receive(:disconnect_channel_provider)

          channel.destroy!

          expect(channel).to be_destroyed
        end
      end
    end
  end

  describe '#update_provider_connection!' do
    let(:channel) do
      create(:channel_whatsapp, provider: 'baileys', validate_provider_config: false, sync_templates: false)
    end

    it 'does not bump the inbox timestamp (avoids invalidating the account inbox cache)' do
      inbox = channel.inbox

      expect do
        channel.update_provider_connection!(connection: 'open')
      end.not_to(change { inbox.reload.updated_at })
    end

    it 'persists the new connection status' do
      channel.update_provider_connection!(connection: 'open')

      expect(channel.reload.provider_connection).to eq('connection' => 'open')
    end

    it 'pushes a targeted event through the sync dispatcher only' do
      sync_dispatcher = Rails.configuration.dispatcher.sync_dispatcher
      # A first-time connection state also invalidates the inbox cache key, which rides
      # the same dispatcher — allow it so this example stays about the targeted event.
      allow(sync_dispatcher).to receive(:dispatch)
      expect(sync_dispatcher).to receive(:dispatch).with(
        Events::Types::INBOX_PROVIDER_CONNECTION_UPDATED,
        anything,
        hash_including(inbox: channel.inbox, provider_connection: { 'connection' => 'open' })
      )

      channel.update_provider_connection!(connection: 'open')
    end

    it 'does not push or save when the connection status is unchanged' do
      channel.update_provider_connection!(connection: 'open')

      sync_dispatcher = Rails.configuration.dispatcher.sync_dispatcher
      expect(sync_dispatcher).not_to receive(:dispatch)
      expect(channel).not_to receive(:save!)

      channel.update_provider_connection!(connection: 'open')
    end

    it 'treats a nil payload as a no-op instead of raising' do
      expect { channel.update_provider_connection!(nil) }.not_to raise_error
      expect(channel.reload.provider_connection).to eq({})
    end

    # The realtime event only reaches clients online at that moment; everyone else
    # reads the inbox from IndexedDB until the account cache key moves.
    it 'invalidates the inbox cache key when the connection state changes' do
      channel.update_provider_connection!(connection: 'open')

      expect(channel.account).to receive(:update_cache_key).with('inbox')

      channel.update_provider_connection!(connection: 'close')
    end

    it 'does not invalidate the cache key for heartbeat fields that ride the same column' do
      channel.update_provider_connection!(connection: 'open')

      expect(channel.account).not_to receive(:update_cache_key)

      # Same connection, new QR — this happens constantly and must not trigger a
      # full inbox refetch on every client.
      channel.update_provider_connection!(connection: 'open', qr_data_url: 'data:image/png;base64,AAA')
    end
  end

  describe 'payment issue alert' do
    let(:channel) { create(:channel_whatsapp, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false) }
    let(:payment_error) { { 'error_code' => 131_042, 'error_description' => 'Business eligibility payment issue' } }

    it 'is raised by the health check while Meta reports the payment issue' do
      channel.update_health_summary!(health_errors: [payment_error])

      expect(channel.reload.payment_issue).to include('source' => 'health_check')
      expect(channel.provider_connection_data[:payment_issue]).to include('source' => 'health_check')
    end

    it 'is lowered by the health check once Meta stops reporting it' do
      channel.update_health_summary!(health_errors: [payment_error])
      channel.update_health_summary!(health_errors: [])

      expect(channel.reload.payment_issue).to be_nil
    end

    it 'is not lowered by a health check when a failed send raised it' do
      channel.flag_payment_issue!
      channel.update_health_summary!(health_errors: [])

      expect(channel.reload.payment_issue).to include('source' => 'send_failure')
    end

    it 'keeps when it was first raised when the health check confirms a failed send' do
      channel.flag_payment_issue!
      since = channel.reload.payment_issue['since']
      travel 1.hour do
        channel.update_health_summary!(health_errors: [payment_error])
      end

      expect(channel.reload.payment_issue).to eq('since' => since, 'source' => 'health_check')
    end

    it 'never raises for a Baileys number' do
      baileys = create(:channel_whatsapp, provider: 'baileys', validate_provider_config: false, sync_templates: false)
      baileys.flag_payment_issue!

      expect(baileys.reload.payment_issue).to be_nil
    end

    it 'refreshes the cached inbox list when the alert changes' do
      expect(channel).to receive(:invalidate_inbox_cache_key)

      channel.flag_payment_issue!
    end
  end

  describe '#update_reachout_time_lock!' do
    let(:channel) do
      create(:channel_whatsapp, provider: 'baileys', validate_provider_config: false, sync_templates: false,
                                provider_connection: { 'connection' => 'open', 'epoch' => 7 })
    end

    it 'merges the lock without touching connection or epoch' do
      channel.update_reachout_time_lock!({ is_active: true, time_enforcement_ends: '2026-06-19T21:52:39.000Z' })

      expect(channel.reload.provider_connection).to eq(
        'connection' => 'open',
        'epoch' => 7,
        'reachout_time_lock' => { 'is_active' => true, 'time_enforcement_ends' => '2026-06-19T21:52:39.000Z' }
      )
    end

    it 'broadcasts the updated provider_connection' do
      sync_dispatcher = Rails.configuration.dispatcher.sync_dispatcher
      expect(sync_dispatcher).to receive(:dispatch).with(
        Events::Types::INBOX_PROVIDER_CONNECTION_UPDATED,
        anything,
        hash_including(inbox: channel.inbox)
      )

      channel.update_reachout_time_lock!({ is_active: true })
    end

    it 'is a no-op when the lock is unchanged' do
      channel.update_reachout_time_lock!({ is_active: true })

      sync_dispatcher = Rails.configuration.dispatcher.sync_dispatcher
      expect(sync_dispatcher).not_to receive(:dispatch)

      channel.update_reachout_time_lock!({ is_active: true })
    end

    it 'returns without raising or broadcasting when passed nil (404/fetch error)' do
      expect(channel.provider_connection).to be_present # realize the record before arming the dispatch guard

      sync_dispatcher = Rails.configuration.dispatcher.sync_dispatcher
      expect(sync_dispatcher).not_to receive(:dispatch)

      expect { channel.update_reachout_time_lock!(nil) }.not_to raise_error
    end
  end

  describe '#update_new_chat_cap!' do
    let(:channel) do
      create(:channel_whatsapp, provider: 'baileys', validate_provider_config: false, sync_templates: false,
                                provider_connection: { 'connection' => 'open', 'epoch' => 7 })
    end

    it 'persists only the UI-relevant keys, dropping server_sent_timestamp' do
      channel.update_new_chat_cap!({
                                     capping_status: 'CAPPED',
                                     ote_status: 'ELIGIBLE',
                                     mv_status: 'NOT_ELIGIBLE',
                                     total_quota: 100,
                                     used_quota: 100,
                                     cycle_start_timestamp: '1781640000',
                                     cycle_end_timestamp: '1781699999',
                                     server_sent_timestamp: '1781645846'
                                   })

      expect(channel.reload.provider_connection).to eq(
        'connection' => 'open',
        'epoch' => 7,
        'new_chat_cap' => {
          'capping_status' => 'CAPPED',
          'ote_status' => 'ELIGIBLE',
          'mv_status' => 'NOT_ELIGIBLE',
          'total_quota' => 100,
          'used_quota' => 100,
          'cycle_start_timestamp' => '1781640000',
          'cycle_end_timestamp' => '1781699999'
        }
      )
    end

    it 'is a no-op when the cap is unchanged' do
      cap = { capping_status: 'FIRST_WARNING', total_quota: 100, used_quota: 50 }
      channel.update_new_chat_cap!(cap)

      sync_dispatcher = Rails.configuration.dispatcher.sync_dispatcher
      expect(sync_dispatcher).not_to receive(:dispatch)

      channel.update_new_chat_cap!(cap)
    end

    it 'returns without raising or broadcasting when passed nil (404/fetch error)' do
      expect(channel.provider_connection).to be_present # realize the record before arming the dispatch guard

      sync_dispatcher = Rails.configuration.dispatcher.sync_dispatcher
      expect(sync_dispatcher).not_to receive(:dispatch)

      expect { channel.update_new_chat_cap!(nil) }.not_to raise_error
    end
  end

  describe '#provider_connection_data' do
    let(:channel) do
      create(:channel_whatsapp, provider: 'baileys', validate_provider_config: false, sync_templates: false,
                                provider_connection: {
                                  'connection' => 'open',
                                  'qr_data_url' => 'data:image/png;base64,test',
                                  'pairing_code' => 'ABCD1234',
                                  'error' => 'some_error'
                                })
    end

    context 'when user is an administrator' do
      it 'includes qr_data_url, pairing_code and error in the response' do
        account_user = create(:account_user, account: channel.account, role: :administrator)
        allow(Current).to receive(:account_user).and_return(account_user)

        data = channel.provider_connection_data

        expect(data).to eq({
                             connection: 'open',
                             qr_data_url: 'data:image/png;base64,test',
                             pairing_code: 'ABCD1234',
                             error: 'some_error'
                           })
      end
    end

    context 'when user is a manager' do
      it 'includes the pairing code too' do
        account_user = create(:account_user, account: channel.account, role: :manager)
        allow(Current).to receive(:account_user).and_return(account_user)

        expect(channel.provider_connection_data[:pairing_code]).to eq('ABCD1234')
      end
    end

    context 'when user is not an administrator' do
      it 'excludes qr_data_url, pairing_code and error from the response' do
        account_user = create(:account_user, account: channel.account, role: :agent)
        allow(Current).to receive(:account_user).and_return(account_user)

        data = channel.provider_connection_data

        expect(data).to eq({ connection: 'open' })
      end
    end

    context 'when Current.account_user is nil' do
      it 'excludes qr_data_url and error from the response' do
        allow(Current).to receive(:account_user).and_return(nil)

        data = channel.provider_connection_data

        expect(data).to eq({ connection: 'open' })
      end
    end

    context 'when a reach-out time-lock is present' do
      let(:channel) do
        create(:channel_whatsapp, provider: 'baileys', validate_provider_config: false, sync_templates: false,
                                  provider_connection: {
                                    'connection' => 'open',
                                    'reachout_time_lock' => { 'is_active' => true, 'time_enforcement_ends' => '2026-06-19T21:52:39.000Z' }
                                  })
      end

      it 'exposes the lock to non-administrators (agents see the banner too)' do
        account_user = create(:account_user, account: channel.account, role: :agent)
        allow(Current).to receive(:account_user).and_return(account_user)

        data = channel.provider_connection_data

        expect(data).to eq({
                             connection: 'open',
                             reachout_time_lock: { 'is_active' => true, 'time_enforcement_ends' => '2026-06-19T21:52:39.000Z' }
                           })
      end
    end

    context 'when a send stall is present' do
      let(:channel) do
        create(:channel_whatsapp, provider: 'baileys', validate_provider_config: false, sync_templates: false,
                                  provider_connection: {
                                    'connection' => 'open',
                                    'send_stall' => { 'consecutive_timeouts' => 3, 'action' => 'suppressed' }
                                  })
      end

      # The connection still reads 'open', so without it the agent's view has nothing to warn with.
      it 'exposes the stall to non-administrators' do
        account_user = create(:account_user, account: channel.account, role: :agent)
        allow(Current).to receive(:account_user).and_return(account_user)

        expect(channel.provider_connection_data).to eq({
                                                         connection: 'open',
                                                         send_stall: { 'consecutive_timeouts' => 3, 'action' => 'suppressed' }
                                                       })
      end
    end

    context 'when a new-chat cap is present' do
      let(:channel) do
        create(:channel_whatsapp, provider: 'baileys', validate_provider_config: false, sync_templates: false,
                                  provider_connection: {
                                    'connection' => 'open',
                                    'new_chat_cap' => { 'capping_status' => 'CAPPED', 'total_quota' => 100, 'used_quota' => 100 }
                                  })
      end

      it 'exposes the cap to non-administrators' do
        account_user = create(:account_user, account: channel.account, role: :agent)
        allow(Current).to receive(:account_user).and_return(account_user)

        data = channel.provider_connection_data

        expect(data).to eq({
                             connection: 'open',
                             new_chat_cap: { 'capping_status' => 'CAPPED', 'total_quota' => 100, 'used_quota' => 100 }
                           })
      end
    end
  end

  describe '#convert_provider!' do
    let(:channel) do
      create(:channel_whatsapp,
             provider: 'baileys',
             provider_connection: { 'connection' => 'open' },
             validate_provider_config: false,
             sync_templates: false)
    end

    let(:new_cloud_config) do
      { 'api_key' => 'new_cloud_key', 'phone_number_id' => 'new_phone_id', 'business_account_id' => 'new_waba_id', 'app_secret' => 'new_secret' }
    end

    before do
      stub_request(:delete, "#{channel.provider_config['provider_url']}/connections/#{channel.phone_number}")
        .to_return(status: 200)
      stub_request(:get, %r{graph\.facebook\.com/v\d+\.\d+/.*message_templates})
        .to_return(status: 200, body: { data: [] }.to_json, headers: { 'Content-Type' => 'application/json' })
      stub_request(:get, %r{graph\.facebook\.com/v\d+\.\d+/me\?})
        .to_return(status: 200, body: { id: '1' }.to_json, headers: { 'Content-Type' => 'application/json' })
      stub_request(:delete, %r{graph\.facebook\.com/v\d+\.\d+/.*/subscribed_apps})
        .to_return(status: 200, body: { success: true }.to_json, headers: { 'Content-Type' => 'application/json' })
      webhook_setup_service = instance_double(Whatsapp::WebhookSetupService, perform: nil)
      allow(Whatsapp::WebhookSetupService).to receive(:new).and_return(webhook_setup_service)
    end

    it 'swaps provider and provider_config atomically' do
      channel.convert_provider!(new_provider: 'whatsapp_cloud', new_provider_config: new_cloud_config)

      channel.reload
      expect(channel.provider).to eq('whatsapp_cloud')
      expect(channel.provider_config).to include(new_cloud_config)
      expect(channel.provider_config).not_to have_key('provider_url')
    end

    it 'clears provider_connection and message_templates' do
      channel.convert_provider!(new_provider: 'whatsapp_cloud', new_provider_config: new_cloud_config)

      channel.reload
      expect(channel.provider_connection).to eq({})
      expect(channel.message_templates).to eq({})
      expect(channel.message_templates_last_updated).to be_nil
    end

    it 'calls disconnect on the old provider when supported' do
      disconnect_url = "#{channel.provider_config['provider_url']}/connections/#{channel.phone_number}"

      channel.convert_provider!(new_provider: 'whatsapp_cloud', new_provider_config: new_cloud_config)

      expect(WebMock).to have_requested(:delete, disconnect_url)
    end

    it 'does not raise when the old provider has no disconnect method' do
      cloud_channel = create(:channel_whatsapp,
                             provider: 'whatsapp_cloud',
                             provider_config: {
                               'source' => 'embedded_signup',
                               'api_key' => 'old_key',
                               'phone_number_id' => 'old_phone_id',
                               'business_account_id' => 'old_waba_id'
                             },
                             validate_provider_config: false,
                             sync_templates: false)

      expect do
        cloud_channel.convert_provider!(
          new_provider: 'baileys',
          new_provider_config: { 'provider_url' => 'https://baileys.api', 'api_key' => 'k' }
        )
      end.not_to raise_error
    end

    it 'rolls back and raises when the new provider config is invalid, leaving the old provider session untouched' do
      # The factory installs a singleton `validate_provider_config` stub that
      # bypasses validation; reload from DB to get a clean instance.
      fresh_channel = described_class.find(channel.id)
      cloud_service = instance_double(Whatsapp::Providers::WhatsappCloudService, validate_provider_config?: false)
      allow(Whatsapp::Providers::WhatsappCloudService).to receive(:new).and_return(cloud_service)
      disconnect_url = "#{fresh_channel.provider_config['provider_url']}/connections/#{fresh_channel.phone_number}"

      expect do
        fresh_channel.convert_provider!(new_provider: 'whatsapp_cloud', new_provider_config: { 'api_key' => 'bad' })
      end.to(raise_error { |error| expect(error.class.name).to eq('ActiveRecord::RecordInvalid') })

      fresh_channel.reload
      expect(fresh_channel.provider).to eq('baileys')
      expect(WebMock).not_to have_requested(:delete, disconnect_url)
    end

    it 'triggers webhook setup on the new provider when auto-setup applies' do
      webhook_setup_service = instance_double(Whatsapp::WebhookSetupService, perform: nil)
      allow(Whatsapp::WebhookSetupService).to receive(:new).and_return(webhook_setup_service)

      channel.convert_provider!(new_provider: 'whatsapp_cloud', new_provider_config: new_cloud_config)

      expect(Whatsapp::WebhookSetupService).to have_received(:new).with(channel, 'new_waba_id', 'new_cloud_key')
      expect(webhook_setup_service).to have_received(:perform)
    end

    it 'does not trigger webhook setup when the new provider does not auto-setup' do
      cloud_channel = create(:channel_whatsapp,
                             provider: 'whatsapp_cloud',
                             provider_config: {
                               'source' => 'embedded_signup',
                               'api_key' => 'old_key',
                               'phone_number_id' => 'old_phone_id',
                               'business_account_id' => 'old_waba_id'
                             },
                             validate_provider_config: false,
                             sync_templates: false)
      allow(Whatsapp::WebhookSetupService).to receive(:new)

      cloud_channel.convert_provider!(
        new_provider: 'baileys',
        new_provider_config: { 'provider_url' => 'https://baileys.api', 'api_key' => 'k' }
      )

      expect(Whatsapp::WebhookSetupService).not_to have_received(:new)
    end

    it 'rejects no-op conversions targeting the current provider' do
      original_templates_count = channel.message_templates.count

      expect do
        channel.convert_provider!(new_provider: 'baileys', new_provider_config: channel.provider_config)
      end.to(raise_error { |error| expect(error.class.name).to eq('ActiveRecord::RecordInvalid') })

      channel.reload
      expect(channel.provider_connection).to eq('connection' => 'open')
      expect(channel.message_templates.count).to eq(original_templates_count)
    end

    it 'aborts and does not persist the new provider when the disconnect fails' do
      original_templates_count = channel.message_templates.count
      baileys_service = instance_double(Whatsapp::Providers::WhatsappBaileysService)
      allow(Whatsapp::Providers::WhatsappBaileysService).to receive(:new).and_return(baileys_service)
      allow(baileys_service).to receive(:disconnect_channel_provider).and_raise(StandardError, 'boom')

      expect do
        channel.convert_provider!(new_provider: 'whatsapp_cloud', new_provider_config: new_cloud_config)
      end.to(raise_error { |error| expect(error.class.name).to eq('StandardError') })

      channel.reload
      expect(channel.provider).to eq('baileys')
      expect(channel.message_templates.count).to eq(original_templates_count)
    end

    it 'swallows and logs errors raised by post-conversion template sync' do
      # Bypass both the factory's singleton `sync_templates` stub and validation,
      # so we can observe the rescue branch on the real instance.
      fresh_channel = described_class.find(channel.id)
      cloud_service = instance_double(
        Whatsapp::Providers::WhatsappCloudService,
        validate_provider_config?: true
      )
      allow(Whatsapp::Providers::WhatsappCloudService).to receive(:new).and_return(cloud_service)
      # Some provider services stamp `message_templates_last_updated` before
      # the remote fetch; emulate that by setting the timestamp right before
      # the raise, so the rescue must reset it to avoid a "synced" state.
      allow(fresh_channel).to receive(:sync_templates) do
        fresh_channel.mark_message_templates_updated
        raise StandardError, 'boom'
      end
      allow(Rails.logger).to receive(:error)

      expect do
        fresh_channel.convert_provider!(new_provider: 'whatsapp_cloud', new_provider_config: new_cloud_config)
      end.not_to raise_error

      fresh_channel.reload
      expect(fresh_channel.provider).to eq('whatsapp_cloud')
      expect(fresh_channel.provider_connection).to eq({})
      expect(fresh_channel.message_templates).to eq({})
      expect(fresh_channel.message_templates_last_updated).to be_nil
      expect(Rails.logger).to have_received(:error).with(/Post-conversion template sync failed.*boom/)
    end

    context 'when converting from whatsapp_cloud to baileys' do
      let(:cloud_channel) do
        create(:channel_whatsapp,
               provider: 'whatsapp_cloud',
               provider_config: {
                 'source' => 'embedded_signup',
                 'api_key' => 'old_key',
                 'phone_number_id' => 'old_phone_id',
                 'business_account_id' => 'old_waba_id'
               },
               validate_provider_config: false,
               sync_templates: false)
      end
      let(:new_baileys_config) { { 'provider_url' => 'https://baileys.api', 'api_key' => 'new_baileys_key' } }

      before do
        stub_request(:delete, %r{https://baileys\.api/connections/.*})
          .to_return(status: 200)
      end

      it 'invokes WebhookTeardownService on the old cloud channel before swapping' do
        teardown_service = instance_double(Whatsapp::WebhookTeardownService, perform: nil)
        allow(Whatsapp::WebhookTeardownService).to receive(:new).with(cloud_channel).and_return(teardown_service)

        cloud_channel.convert_provider!(new_provider: 'baileys', new_provider_config: new_baileys_config)

        expect(Whatsapp::WebhookTeardownService).to have_received(:new).with(cloud_channel)
        expect(teardown_service).to have_received(:perform)
      end

      it 'swallows and logs errors raised by pre-conversion webhook teardown' do
        teardown_service = instance_double(Whatsapp::WebhookTeardownService)
        allow(Whatsapp::WebhookTeardownService).to receive(:new).with(cloud_channel).and_return(teardown_service)
        allow(teardown_service).to receive(:perform).and_raise(StandardError, 'teardown boom')
        allow(Rails.logger).to receive(:error)

        expect do
          cloud_channel.convert_provider!(new_provider: 'baileys', new_provider_config: new_baileys_config)
        end.not_to raise_error

        cloud_channel.reload
        expect(cloud_channel.provider).to eq('baileys')
        expect(Rails.logger).to have_received(:error).with(/Pre-conversion webhook teardown failed.*teardown boom/)
      end

      it 'resets the teardown guard so a subsequent destroy still tears down webhooks' do
        teardown_service = instance_double(Whatsapp::WebhookTeardownService, perform: nil)
        allow(Whatsapp::WebhookTeardownService).to receive(:new).and_return(teardown_service)

        cloud_channel.convert_provider!(new_provider: 'baileys', new_provider_config: new_baileys_config)
        # The convert path no longer matches the teardown branch (provider is
        # now baileys), so destroy! hitting teardown_webhooks again proves the
        # `@webhook_teardown_initiated` guard was reset by the ensure block.
        cloud_channel.destroy!

        # One teardown from the pre-conversion branch, one from destroy.
        expect(teardown_service).to have_received(:perform).twice
      end
    end
  end

  describe '#sync_group' do
    it 'delegates to provider_service when it supports sync_group' do
      channel = create(:channel_whatsapp, provider: 'baileys', validate_provider_config: false, sync_templates: false)
      conversation = create(:conversation, inbox: channel.inbox, account: channel.account)
      provider_double = instance_double(Whatsapp::Providers::WhatsappBaileysService, sync_group: nil)
      allow(Whatsapp::Providers::WhatsappBaileysService).to receive(:new)
        .with(whatsapp_channel: channel)
        .and_return(provider_double)

      channel.sync_group(conversation)

      expect(provider_double).to have_received(:sync_group).with(conversation, soft: false)
    end

    it 'does nothing when provider_service does not support sync_group' do
      channel = create(:channel_whatsapp, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
      conversation = create(:conversation, inbox: channel.inbox, account: channel.account)
      provider_double = instance_double(Whatsapp::Providers::WhatsappCloudService)
      allow(Whatsapp::Providers::WhatsappCloudService).to receive(:new)
        .with(whatsapp_channel: channel)
        .and_return(provider_double)

      expect(channel.sync_group(conversation)).to be_nil
    end
  end

  describe '#supports_reactions?' do
    it 'returns true for whatsapp_cloud provider' do
      channel = create(:channel_whatsapp, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
      expect(channel.supports_reactions?).to be(true)
    end

    it 'returns true for baileys provider' do
      channel = create(:channel_whatsapp, provider: 'baileys', validate_provider_config: false, sync_templates: false)
      expect(channel.supports_reactions?).to be(true)
    end

    it 'returns true for zapi provider' do
      channel = create(:channel_whatsapp, provider: 'zapi', validate_provider_config: false, sync_templates: false)
      expect(channel.supports_reactions?).to be(true)
    end

    it 'returns false for default (360dialog) provider' do
      channel = create(:channel_whatsapp, provider: 'default', validate_provider_config: false, sync_templates: false)
      expect(channel.supports_reactions?).to be(false)
    end
  end

  describe 'history import helpers' do
    let(:channel) do
      create(:channel_whatsapp,
             provider: 'baileys',
             provider_config: { history_import_days: 30 },
             validate_provider_config: false,
             sync_templates: false)
    end

    it 'reads history_import_days from provider_config' do
      expect(channel.history_import_days).to eq(30)
    end

    it 'returns 0 when the key is absent' do
      channel.update!(provider_config: channel.provider_config.except('history_import_days'))
      expect(channel.history_import_days).to eq(0)
    end

    it 'considers import enabled only for baileys with positive days' do
      expect(channel.history_import_enabled?).to be(true)

      channel.update!(provider_config: channel.provider_config.merge('history_import_days' => 0))
      expect(channel.history_import_enabled?).to be(false)

      cloud = create(:channel_whatsapp, provider: 'whatsapp_cloud',
                                        provider_config: { history_import_days: 30 },
                                        validate_provider_config: false, sync_templates: false)
      expect(cloud.history_import_enabled?).to be(false)
    end

    it 'merges updates into provider_connection.history_import' do
      channel.update_history_import_state!(status: 'in_progress', processed_batches: 1)
      channel.update_history_import_state!(processed_batches: 2, messages_imported: 50)

      expect(channel.reload.history_import_state).to include(
        'status' => 'in_progress',
        'processed_batches' => 2,
        'messages_imported' => 50
      )
    end
  end

  describe '#voice_enabled?' do
    let(:account) { create(:account) }

    before { account.enable_features!('channel_voice') }

    it 'returns true for embedded-signup whatsapp_cloud channels with calling_enabled' do
      channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud',
                                          validate_provider_config: false, sync_templates: false)
      channel.update!(provider_config: channel.provider_config.merge('source' => 'embedded_signup', 'calling_enabled' => true))

      expect(channel.voice_enabled?).to be true
    end

    it 'returns false for whatsapp_cloud channels without embedded_signup source' do
      channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud',
                                          validate_provider_config: false, sync_templates: false)
      channel.update!(provider_config: channel.provider_config.merge('source' => 'manual', 'app_secret' => 'secret', 'calling_enabled' => true))

      expect(channel.voice_enabled?).to be false
    end

    it 'returns false for default-provider channels (360dialog) even with calling_enabled' do
      channel = create(:channel_whatsapp, account: account, provider: 'default',
                                          validate_provider_config: false, sync_templates: false)
      channel.update!(provider_config: channel.provider_config.merge('source' => 'embedded_signup', 'calling_enabled' => true))

      expect(channel.voice_enabled?).to be false
    end

    it 'returns false when the channel_voice feature is disabled on the account' do
      account.disable_features!('channel_voice')
      channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud',
                                          validate_provider_config: false, sync_templates: false)
      channel.update!(provider_config: channel.provider_config.merge('source' => 'embedded_signup', 'calling_enabled' => true))

      expect(channel.voice_enabled?).to be false
    end
  end

  describe '#inbound_calls_enabled?' do
    let(:account) { create(:account) }

    it 'returns true by default when nothing has been toggled' do
      channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud',
                                          validate_provider_config: false, sync_templates: false)
      expect(channel.inbound_calls_enabled?).to be true
    end

    it 'returns false only when explicitly disabled in provider_config' do
      channel = create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud',
                                          validate_provider_config: false, sync_templates: false)
      channel.update!(provider_config: channel.provider_config.merge('inbound_calls_enabled' => false))

      expect(channel.inbound_calls_enabled?).to be false
    end
  end
end
