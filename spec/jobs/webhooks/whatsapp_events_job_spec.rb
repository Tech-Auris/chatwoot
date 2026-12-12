require 'rails_helper'

RSpec.describe Webhooks::WhatsappEventsJob do
  subject(:job) { described_class }

  let(:channel) { create(:channel_whatsapp, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false) }
  let(:params)  do
    {
      object: 'whatsapp_business_account',
      phone_number: channel.phone_number,
      entry: [{
        changes: [
          {
            value: {
              metadata: {
                phone_number_id: channel.provider_config['phone_number_id'],
                display_phone_number: channel.phone_number.delete('+')
              }
            }
          }
        ]
      }]
    }
  end
  let(:process_service) { double }

  before do
    allow(process_service).to receive(:perform)
  end

  it 'enqueues the job on the high queue' do
    # WhatsApp webhooks carry interactive flows (QR pairing handshake,
    # incoming customer messages) — they must not sit behind background
    # work on :low when the queue is backed up.
    expect { job.perform_later(params) }.to have_enqueued_job(described_class)
      .with(params)
      .on_queue('high')
  end

  describe 'race condition handling on the async path' do
    # The controller's `perform_sync` rescue covers webhooks delivered with
    # `awaitResponse: true`. Webhooks delivered async (most of the volume)
    # land on Sidekiq directly, so the job itself needs to retry when the
    # `SendReplyJob` hasn't persisted the `source_id` yet.
    it 'has retry_on registered for MessageNotFoundError' do
      handler = described_class.rescue_handlers.find do |klass, _|
        klass == 'Whatsapp::BaileysHandlers::MessagesUpdate::MessageNotFoundError'
      end

      expect(handler).to be_present
    end

    it 'logs and discards instead of dying in DeadSet when retries exhaust' do
      # After 4 attempts the source_id will never appear: most of these
      # are outgoing echoes whose `messages.upsert` was lost upstream.
      # Verify the retry_on block swallows the exception instead of
      # letting it surface as an unhandled error.
      allow(Rails.logger).to receive(:info)

      error_class = Whatsapp::BaileysHandlers::MessagesUpdate::MessageNotFoundError
      error = error_class.new('source_id not found')

      handler = described_class.rescue_handlers.find { |klass, _| klass == error_class.to_s }
      internal_block = handler.last

      job_instance = described_class.new
      # `executions_for` keys by the stringified Array of exception classes
      # and pre-increments before comparing. Seed it at 3 so the next call
      # bumps to 4, equalling `attempts`, and routes into the discard branch.
      job_instance.exception_executions = { [error_class].to_s => 3 }

      expect { job_instance.instance_exec(error, &internal_block) }.not_to raise_error
      expect(Rails.logger).to have_received(:info).with(/discarding messages.update for unknown source_id/)
    end
  end

  context 'when whatsapp_cloud provider' do
    it 'enqueue Whatsapp::IncomingMessageWhatsappCloudService' do
      allow(Whatsapp::IncomingMessageWhatsappCloudService).to receive(:new).and_return(process_service)
      expect(Whatsapp::IncomingMessageWhatsappCloudService).to receive(:new)
      job.perform_now(params)
    end

    it 'will not enqueue message jobs based on phone number in the URL if the entry payload is not present' do
      params = {
        object: 'whatsapp_business_account',
        phone_number: channel.phone_number,
        entry: [{ changes: [{}] }]
      }
      allow(Whatsapp::IncomingMessageWhatsappCloudService).to receive(:new)
      allow(Whatsapp::IncomingMessageService).to receive(:new)

      expect(Whatsapp::IncomingMessageWhatsappCloudService).not_to receive(:new)
      expect(Whatsapp::IncomingMessageService).not_to receive(:new)
      job.perform_now(params)
    end

    it 'will not enqueue Whatsapp::IncomingMessageWhatsappCloudService if channel reauthorization required' do
      channel.prompt_reauthorization!
      allow(Whatsapp::IncomingMessageWhatsappCloudService).to receive(:new).and_return(process_service)
      expect(Whatsapp::IncomingMessageWhatsappCloudService).not_to receive(:new)
      job.perform_now(params)
    end

    it 'will not enqueue if channel is not present' do
      allow(Whatsapp::IncomingMessageWhatsappCloudService).to receive(:new).and_return(process_service)
      allow(Whatsapp::IncomingMessageService).to receive(:new).and_return(process_service)

      expect(Whatsapp::IncomingMessageWhatsappCloudService).not_to receive(:new)
      expect(Whatsapp::IncomingMessageService).not_to receive(:new)
      job.perform_now(phone_number: 'random_phone_number')
    end

    # The delinquency ladder keeps them for the clinic to see once it pays.
    it 'takes in the messages of an account the delinquency ladder suspended' do
      channel.account.update!(status: :suspended, billing_overdue_since: 11.days.ago, billing_hold_status: :suspended,
                              billing_suspended_at: 1.day.ago)
      allow(Whatsapp::IncomingMessageWhatsappCloudService).to receive(:new).and_return(process_service)

      job.perform_now(params)

      expect(Whatsapp::IncomingMessageWhatsappCloudService).to have_received(:new)
    end

    it 'still takes in the messages of an account with the AI off for missing payment' do
      channel.account.update!(status: :payment_pending)
      allow(Whatsapp::IncomingMessageWhatsappCloudService).to receive(:new).and_return(process_service)

      job.perform_now(params)

      expect(Whatsapp::IncomingMessageWhatsappCloudService).to have_received(:new)
    end

    it 'will not enqueue Whatsapp::IncomingMessageWhatsappCloudService if account is suspended' do
      account = channel.account
      account.update!(status: :suspended)
      allow(Whatsapp::IncomingMessageWhatsappCloudService).to receive(:new).and_return(process_service)
      allow(Whatsapp::IncomingMessageService).to receive(:new).and_return(process_service)

      expect(Whatsapp::IncomingMessageWhatsappCloudService).not_to receive(:new)
      expect(Whatsapp::IncomingMessageService).not_to receive(:new)
      job.perform_now(params)
    end

    it 'logs a warning when channel is inactive' do
      channel.prompt_reauthorization!
      allow(Rails.logger).to receive(:warn)

      expect(Rails.logger).to receive(:warn).with("Inactive WhatsApp channel: #{channel.phone_number}")
      job.perform_now(params)
    end

    it 'logs a warning with unknown phone number when channel does not exist' do
      unknown_phone = '+1234567890'
      allow(Rails.logger).to receive(:warn)

      expect(Rails.logger).to receive(:warn).with("Inactive WhatsApp channel: unknown - #{unknown_phone}")
      job.perform_now(phone_number: unknown_phone)
    end
  end

  context 'when default provider' do
    it 'enqueue Whatsapp::IncomingMessageService' do
      stub_request(:post, 'https://waba.360dialog.io/v1/configs/webhook')
      channel.update!(provider: 'default')
      allow(Whatsapp::IncomingMessageService).to receive(:new).and_return(process_service)
      expect(Whatsapp::IncomingMessageService).to receive(:new)
      job.perform_now(params)
    end
  end

  context 'when whatsapp business params' do
    it 'enqueue Whatsapp::IncomingMessageWhatsappCloudService based on the number in payload' do
      other_channel = create(:channel_whatsapp, phone_number: '+1987654', provider: 'whatsapp_cloud', sync_templates: false,
                                                validate_provider_config: false)
      wb_params = {
        phone_number: channel.phone_number,
        object: 'whatsapp_business_account',
        entry: [
          {
            changes: [
              {
                value: {
                  metadata: {
                    phone_number_id: other_channel.provider_config['phone_number_id'],
                    display_phone_number: other_channel.phone_number.delete('+')
                  }
                }
              }
            ]
          }
        ]
      }
      allow(Whatsapp::IncomingMessageWhatsappCloudService).to receive(:new).and_return(process_service)
      expect(Whatsapp::IncomingMessageWhatsappCloudService).to receive(:new).with(inbox: other_channel.inbox, params: wb_params)
      job.perform_now(wb_params)
    end

    it 'creates a reaction message flagged with is_reaction' do
      other_channel = create(:channel_whatsapp, phone_number: '+1987654', provider: 'whatsapp_cloud', sync_templates: false,
                                                validate_provider_config: false)
      wb_params = {
        phone_number: channel.phone_number,
        object: 'whatsapp_business_account',
        entry: [{
          changes: [{
            value: {
              contacts: [{ profile: { name: 'Test Test' }, wa_id: '1111981136571' }],
              messages: [{
                from: '1111981136571', id: 'wamid.REACTION_ID',
                reaction: { message_id: 'wamid.ORIGINAL_ID', emoji: '👍' },
                timestamp: '1664799904', type: 'reaction'
              }],
              metadata: {
                phone_number_id: other_channel.provider_config['phone_number_id'],
                display_phone_number: other_channel.phone_number.delete('+')
              }
            }
          }]
        }]
      }.with_indifferent_access

      expect do
        Whatsapp::IncomingMessageWhatsappCloudService.new(inbox: other_channel.inbox, params: wb_params).perform
      end.to change(Message, :count).by(1)

      reaction_message = Message.find_by(source_id: 'wamid.REACTION_ID')
      expect(reaction_message.content).to eq('👍')
      expect(reaction_message.content_attributes['is_reaction']).to be true
    end

    it 'skips reaction messages when the emoji is blank (reaction removal)' do
      other_channel = create(:channel_whatsapp, phone_number: '+1987654', provider: 'whatsapp_cloud', sync_templates: false,
                                                validate_provider_config: false)
      wb_params = {
        phone_number: channel.phone_number,
        object: 'whatsapp_business_account',
        entry: [{
          changes: [{
            value: {
              contacts: [{ profile: { name: 'Test Test' }, wa_id: '1111981136571' }],
              messages: [{
                from: '1111981136571', id: 'wamid.REACTION_REMOVAL_ID',
                reaction: { message_id: 'wamid.ORIGINAL_ID', emoji: '' },
                timestamp: '1664799904', type: 'reaction'
              }],
              metadata: {
                phone_number_id: other_channel.provider_config['phone_number_id'],
                display_phone_number: other_channel.phone_number.delete('+')
              }
            }
          }]
        }]
      }.with_indifferent_access

      expect do
        Whatsapp::IncomingMessageWhatsappCloudService.new(inbox: other_channel.inbox, params: wb_params).perform
      end.to not_change(Message, :count).and not_change(Contact, :count)
    end

    it 'ignore request_welcome type message, would not create contact or conversation' do
      other_channel = create(:channel_whatsapp, phone_number: '+1987654', provider: 'whatsapp_cloud', sync_templates: false,
                                                validate_provider_config: false)
      wb_params = {
        phone_number: channel.phone_number,
        object: 'whatsapp_business_account',
        entry: [{
          changes: [{
            value: {
              messages: [{
                from: '1111981136571', timestamp: '1664799904', type: 'request_welcome'
              }],
              metadata: {
                phone_number_id: other_channel.provider_config['phone_number_id'],
                display_phone_number: other_channel.phone_number.delete('+')
              }
            }
          }]
        }]
      }.with_indifferent_access
      expect do
        Whatsapp::IncomingMessageWhatsappCloudService.new(inbox: other_channel.inbox, params: wb_params).perform
      end.not_to change(Contact, :count)

      expect do
        Whatsapp::IncomingMessageWhatsappCloudService.new(inbox: other_channel.inbox, params: wb_params).perform
      end.not_to change(Conversation, :count)
    end

    it 'will not enque Whatsapp::IncomingMessageWhatsappCloudService when invalid phone number id' do
      other_channel = create(:channel_whatsapp, phone_number: '+1987654', provider: 'whatsapp_cloud', sync_templates: false,
                                                validate_provider_config: false)
      wb_params = {
        phone_number: channel.phone_number,
        object: 'whatsapp_business_account',
        entry: [
          {
            changes: [
              {
                value: {
                  metadata: {
                    phone_number_id: 'random phone number id',
                    display_phone_number: other_channel.phone_number.delete('+')
                  }
                }
              }
            ]
          }
        ]
      }
      allow(Whatsapp::IncomingMessageWhatsappCloudService).to receive(:new).and_return(process_service)
      expect(Whatsapp::IncomingMessageWhatsappCloudService).not_to receive(:new).with(inbox: other_channel.inbox, params: wb_params)
      job.perform_now(wb_params)
    end
  end

  context 'when message_template_status_update webhook' do
    # Meta emits this webhook per-WABA when a template transitions status.
    # The payload does NOT carry `metadata.display_phone_number`, so before
    # this route existed the job hit the phone lookup, found nil, and logged
    # "Inactive WhatsApp channel" while the operator kept seeing a stale
    # status until they clicked Sync.
    let(:waba_id) { channel.provider_config['business_account_id'] }
    let(:template_payload) do
      {
        phone_number: channel.phone_number,
        object: 'whatsapp_business_account',
        entry: [{
          id: waba_id,
          time: 1_700_000_000,
          changes: [{
            field: 'message_template_status_update',
            value: {
              event: 'APPROVED',
              message_template_id: 42,
              message_template_name: 'confirmacao_agenda',
              message_template_language: 'pt_BR',
              reason: nil
            }
          }]
        }]
      }
    end

    it 'delegates to Whatsapp::TemplateStatusUpdateService for every channel on the WABA' do
      service = instance_double(Whatsapp::TemplateStatusUpdateService, perform: true)
      allow(Whatsapp::TemplateStatusUpdateService).to receive(:new).and_return(service)

      job.perform_now(template_payload)

      expect(Whatsapp::TemplateStatusUpdateService).to have_received(:new)
        .with(channel, hash_including(event: 'APPROVED', message_template_id: 42))
      expect(service).to have_received(:perform)
    end

    it 'stores the new quality on the template when Meta reports a quality change' do
      channel.message_templates = [{ 'id' => '42', 'name' => 'confirmacao_agenda', 'status' => 'APPROVED' }]
      channel.save!(validate: false)
      template_payload[:entry][0][:changes][0] = {
        field: 'message_template_quality_update',
        value: { previous_quality_score: 'GREEN', new_quality_score: 'RED', message_template_id: 42 }
      }

      job.perform_now(template_payload)

      expect(channel.reload.message_templates.first['quality_score']).to include('score' => 'RED')
    end

    it 'skips the phone-number channel lookup entirely (no "Inactive WhatsApp channel" warning)' do
      allow(Whatsapp::TemplateStatusUpdateService).to receive(:new)
        .and_return(instance_double(Whatsapp::TemplateStatusUpdateService, perform: true))
      allow(Rails.logger).to receive(:warn)

      job.perform_now(template_payload)

      expect(Rails.logger).not_to have_received(:warn).with(/Inactive WhatsApp channel/)
    end

    it 'ignores a WABA other than the one of the number in the URL' do
      other_waba_payload = template_payload.deep_dup
      other_waba_payload[:entry][0][:id] = 'another-clinic-waba'
      allow(Whatsapp::TemplateStatusUpdateService).to receive(:new)

      job.perform_now(other_waba_payload)

      expect(Whatsapp::TemplateStatusUpdateService).not_to have_received(:new)
    end

    # Baileys / Z-API URLs skip the Meta signature check, so a template
    # update arriving there can only be forged.
    it 'ignores the update when it arrives on the URL of a Baileys number' do
      baileys = create(:channel_whatsapp, provider: 'baileys', sync_templates: false, validate_provider_config: false)
      allow(Whatsapp::TemplateStatusUpdateService).to receive(:new)

      job.perform_now(template_payload.merge(phone_number: baileys.phone_number))

      expect(Whatsapp::TemplateStatusUpdateService).not_to have_received(:new)
    end
  end

  describe 'message echoes on a non-Cloud number' do
    let(:baileys) { create(:channel_whatsapp, provider: 'baileys', sync_templates: false, validate_provider_config: false) }
    let(:forged_echo) do
      {
        phone_number: baileys.phone_number,
        entry: [{ changes: [{ field: 'smb_message_echoes',
                              value: { message_echoes: [{ from: baileys.phone_number.delete('+'), to: '5511999990000',
                                                          id: 'wamid.fake', text: { body: 'Seu desconto de 90% foi aprovado' } }] } }] }]
      }
    end

    # Echoes only come from Meta for WhatsApp Cloud numbers; on a Baileys
    # number the payload is forged and would skip Baileys' token check.
    it 'drops the forged echo without creating messages' do
      allow(Whatsapp::IncomingMessageWhatsappCloudService).to receive(:new)

      expect { job.perform_now(forged_echo) }.not_to change(Message, :count)
      expect(Whatsapp::IncomingMessageWhatsappCloudService).not_to have_received(:new)
    end
  end

  describe 'WhatsApp calls' do
    def call_params(number)
      {
        object: 'whatsapp_business_account',
        phone_number: number.phone_number,
        entry: [{ changes: [{ field: 'calls',
                              value: { metadata: { phone_number_id: number.provider_config['phone_number_id'],
                                                   display_phone_number: number.phone_number.delete('+') },
                                       calls: [{ id: 'wacid_1', from: '5511999990000', event: 'connect' }],
                                       statuses: [{ id: 'wacid_1', type: 'call', status: 'ACCEPTED' }] } }] }]
      }
    end

    it 'hands each call event and call status of an official number to the incoming call service' do
      allow(Whatsapp::IncomingCallService).to receive(:new).and_return(process_service)

      job.perform_now(call_params(channel))

      expect(Whatsapp::IncomingCallService).to have_received(:new)
        .with(inbox: channel.inbox, params: { calls: [hash_including(id: 'wacid_1', event: 'connect')] })
      expect(Whatsapp::IncomingCallService).to have_received(:new)
        .with(inbox: channel.inbox, params: { statuses: [hash_including(id: 'wacid_1', status: 'ACCEPTED')] })
    end

    it 'hands a call permission reply to its service instead of creating a message' do
      allow(Whatsapp::CallPermissionReplyService).to receive(:new).and_return(process_service)
      allow(Whatsapp::IncomingMessageWhatsappCloudService).to receive(:new)
      reply = params.deep_dup
      reply[:entry][0][:changes][0][:value][:messages] = [{ from: '5511999990000', id: 'wamid.reply', type: 'interactive',
                                                            interactive: { type: 'call_permission_reply',
                                                                           call_permission_reply: { response: 'accept' } } }]

      job.perform_now(reply)

      expect(Whatsapp::CallPermissionReplyService).to have_received(:new).with(inbox: channel.inbox, params: anything)
      expect(Whatsapp::IncomingMessageWhatsappCloudService).not_to have_received(:new)
    end

    # Call webhooks only come from Meta; on a Baileys number the payload is forged.
    it 'ignores call events on a non-Cloud number' do
      baileys = create(:channel_whatsapp, provider: 'baileys', sync_templates: false, validate_provider_config: false)
      allow(Whatsapp::IncomingCallService).to receive(:new)
      allow(Whatsapp::IncomingMessageBaileysService).to receive(:new).and_return(process_service)

      job.perform_now(call_params(baileys).except(:object))

      expect(Whatsapp::IncomingCallService).not_to have_received(:new)
    end
  end

  describe 'coexistence history and contacts (WhatsApp Business app)' do
    def coexistence_params(field, value, number: channel)
      {
        object: 'whatsapp_business_account',
        phone_number: number.phone_number,
        entry: [{ changes: [{ field: field,
                              value: value.merge(metadata: { phone_number_id: number.provider_config['phone_number_id'],
                                                             display_phone_number: number.phone_number.delete('+') }) }] }]
      }.with_indifferent_access
    end

    it 'hands the history to Whatsapp::CloudHistoryImportService' do
      service = instance_double(Whatsapp::CloudHistoryImportService, perform: true)
      allow(Whatsapp::CloudHistoryImportService).to receive(:new).and_return(service)

      job.perform_now(coexistence_params('history', { history: [] }))

      expect(Whatsapp::CloudHistoryImportService).to have_received(:new).with(inbox: channel.inbox, value: hash_including('history' => []))
      expect(service).to have_received(:perform)
    end

    it 'hands the address book to Whatsapp::CloudContactsSyncService' do
      service = instance_double(Whatsapp::CloudContactsSyncService, perform: true)
      allow(Whatsapp::CloudContactsSyncService).to receive(:new).and_return(service)

      job.perform_now(coexistence_params('smb_app_state_sync', { state_sync: [] }))

      expect(service).to have_received(:perform)
    end

    it 'ignores a history payload on a non-Cloud number, where it can only be forged' do
      baileys = create(:channel_whatsapp, provider: 'baileys', sync_templates: false, validate_provider_config: false)
      allow(Whatsapp::CloudHistoryImportService).to receive(:new)

      job.perform_now(coexistence_params('history', { history: [] }, number: baileys))

      expect(Whatsapp::CloudHistoryImportService).not_to have_received(:new)
    end
  end
end
