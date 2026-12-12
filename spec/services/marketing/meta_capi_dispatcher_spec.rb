require 'rails_helper'

RSpec.describe Marketing::MetaCapiDispatcher do
  let(:account) { create(:account) }
  let(:integration) { create(:marketing_integration, account: account) }
  let!(:pixel) do
    create(:marketing_pixel, marketing_integration: integration, pixel_id: '999888', access_token: 'EAAG_test',
                             test_event_code: 'TEST123', status: :test_mode)
  end
  let(:wa_channel) do
    create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false,
                              provider_config: { 'api_key' => 'k', 'phone_number_id' => 'p', 'business_account_id' => 'WABA_1' })
  end
  let(:wa_inbox) { create(:inbox, account: account, channel: wa_channel) }
  let(:contact) do
    create(:contact, account: account, phone_number: '+5511999999999').tap do |c|
      # Bypass the AR Contact email format validator to test the hasher's
      # normalization (Meta wants lower+trim on our side). Save via
      # update_column so the write skips validation.
      c.update_column(:email, 'Ana@Example.com') # rubocop:disable Rails/SkipsModelValidations
    end
  end
  let(:conversation) do
    create(:conversation, account: account, contact: contact, inbox: wa_inbox,
                          additional_attributes: {
                            'campaign_referral' => { 'ctwa_clid' => 'CLID_ABC', 'title' => 'Ad' }
                          })
  end
  let(:conversion_event) do
    create(:conversion_event, account: account, name: 'Ag', meta_event_name: 'QualifiedLead',
                              trigger_type: :funnel_stage_reached, trigger_config: { 'funnel_stage_id' => 1 })
  end
  let(:dispatch) do
    create(:conversion_event_dispatch,
           account: account, conversion_event: conversion_event, conversation: conversation,
           provider: :meta_capi, marketing_pixel: pixel)
  end

  # Meta returns { events_received: 1 } (or similar) on 2xx. WebMock stub
  # captures the request body into a shared hash so the shape assertions
  # can read it without re-hitting the request registry.
  let(:captured) { { body: nil } }

  def stub_meta_success(body: { 'events_received' => 1, 'fbtrace_id' => 'x' })
    stub_request(:post, %r{graph\.facebook\.com/v20\.0/999888/events}).with do |req|
      captured[:body] = req.body
      true
    end.to_return(status: 200, body: body.to_json, headers: { 'Content-Type' => 'application/json' })
  end

  describe '#perform' do
    it 'marks the dispatch sent on a 2xx response' do
      stub_meta_success

      described_class.new(dispatch: dispatch).perform

      expect(dispatch.reload).to have_attributes(status: 'sent', attempts: 1)
      expect(dispatch.response).to include('events_received' => 1)
      expect(dispatch.last_attempted_at).to be_present
    end

    it 'is a no-op when the dispatch is already sent' do
      dispatch.update!(status: :sent, attempts: 1)

      described_class.new(dispatch: dispatch).perform

      expect(WebMock).not_to have_requested(:post, /graph\.facebook\.com/)
      expect(dispatch.reload.attempts).to eq(1)
    end

    # The operator disabled the pixel after the trigger fired. Not worth retrying.
    it 'marks permanently_failed without calling Meta when the pixel was disabled' do
      pixel.update!(status: :disabled)

      described_class.new(dispatch: dispatch).perform

      expect(dispatch.reload.status).to eq('permanently_failed')
      expect(dispatch.response).to include('permanently_failed_reason' => 'no active meta pixel')
      expect(WebMock).not_to have_requested(:post, /graph\.facebook\.com/)
    end
  end

  describe 'payload shape' do
    let(:sent_body) { JSON.parse(captured[:body]) }

    before do
      stub_meta_success
      described_class.new(dispatch: dispatch).perform
    end

    it 'sends exactly one event with the CAPI click-to-messaging contract' do
      event = sent_body['data'].first
      expect(sent_body['data'].size).to eq(1)
      expect(event).to include(
        'event_name' => 'QualifiedLead',
        'event_id' => dispatch.event_id,
        'action_source' => 'business_messaging',
        'messaging_channel' => 'whatsapp'
      )
      expect(event['event_time']).to eq(dispatch.created_at.to_i)
    end

    # Meta expects SHA256-hashed PII in user_data. The raw values never touch
    # the payload we persist or send.
    it 'hashes email and phone with SHA256 and drops the raw values' do
      event = sent_body['data'].first
      expected_email = Digest::SHA256.hexdigest('ana@example.com')
      expected_phone = Digest::SHA256.hexdigest('5511999999999')

      expect(event['user_data']).to include('em' => [expected_email], 'ph' => [expected_phone])
      expect(sent_body.to_s).not_to include('ana@example.com')
      expect(sent_body.to_s).not_to include('5511999999999')
    end

    it 'forwards the ctwa_clid captured on the conversation' do
      event = sent_body['data'].first
      expect(event['user_data']['ctwa_clid']).to eq('CLID_ABC')
    end

    # Meta rejects WhatsApp messaging events that do not name the number's
    # WhatsApp Business Account.
    it 'sends the WhatsApp Business Account of the inbox' do
      expect(sent_body['data'].first['user_data']['whatsapp_business_account_id']).to eq(wa_channel.provider_config['business_account_id'])
    end

    it 'appends the pixel test_event_code when the pixel is in test_mode' do
      expect(sent_body['test_event_code']).to eq('TEST123')
    end

    it 'includes the pixel access_token so Meta authenticates the call' do
      expect(sent_body['access_token']).to eq('EAAG_test')
    end
  end

  describe 'payload shape — non-WA channels' do
    let(:ig_inbox) { create(:inbox, account: account, channel: create(:channel_instagram, account: account)) }
    let(:ig_conv) do
      create(:conversation, account: account, contact: contact, inbox: ig_inbox,
                            additional_attributes: { 'campaign_referral' => { 'ctwa_clid' => 'IG_CLID' } })
    end
    let(:ig_dispatch) do
      create(:conversion_event_dispatch,
             account: account, conversion_event: conversion_event, conversation: ig_conv,
             provider: :meta_capi, event_id: 'cev-ig-1', marketing_pixel: pixel)
    end

    it 'maps Channel::Instagram to messaging_channel=instagram' do
      stub_meta_success
      described_class.new(dispatch: ig_dispatch).perform

      body = JSON.parse(captured[:body])
      expect(body['data'].first['messaging_channel']).to eq('instagram')
    end
  end

  describe 'a lead from a website form' do
    before do
      conversation.update!(additional_attributes: {
                             'campaign_referral' => { 'source_type' => 'website_form', 'fbclid' => 'IwZX', 'captured_at' => 1_790_596_623 }
                           })
    end

    it 'sends a system_generated event with the fbc built from the fbclid' do
      stub_meta_success
      described_class.new(dispatch: dispatch).perform

      event = JSON.parse(captured[:body])['data'].first
      expect(event['action_source']).to eq('system_generated')
      expect(event).not_to have_key('messaging_channel')
      expect(event['user_data']['fbc']).to eq('fb.1.1790596623000.IwZX')
      expect(event['user_data']).not_to have_key('ctwa_clid')
      expect(event['user_data']['ph']).to be_present
    end
  end

  describe 'active pixel (not test_mode)' do
    before { pixel.update!(status: :active) }

    it 'does not include test_event_code' do
      stub_meta_success
      described_class.new(dispatch: dispatch).perform

      body = JSON.parse(captured[:body])
      expect(body).not_to have_key('test_event_code')
    end
  end

  describe 'contact without PII' do
    before do
      contact.update!(email: nil, phone_number: nil)
      stub_meta_success
    end

    # Meta still accepts the event with only ctwa_clid in user_data; we let
    # them decide how to match.
    it 'sends the event with user_data containing only ctwa_clid' do
      described_class.new(dispatch: dispatch).perform

      user_data = JSON.parse(captured[:body])['data'].first['user_data']
      expect(user_data).to eq('ctwa_clid' => 'CLID_ABC', 'whatsapp_business_account_id' => wa_channel.provider_config['business_account_id'])
    end
  end

  # Events Meta is certain to reject are never sent; the reason is kept on the
  # dispatch for whoever looks at why the pixel got nothing.
  describe 'events Meta would reject' do
    def expect_not_sent(reason)
      described_class.new(dispatch: dispatch).perform

      expect(a_request(:post, /graph\.facebook\.com/)).not_to have_been_made
      expect(dispatch.reload.status).to eq('permanently_failed')
      expect(dispatch.response['permanently_failed_reason']).to eq(reason)
    end

    it 'does not send a WhatsApp event from a Baileys number, which has no WhatsApp Business Account' do
      wa_channel.update!(provider: 'baileys', provider_config: {})

      expect_not_sent('whatsapp number without a WhatsApp Business Account')
    end

    it 'does not send a WhatsApp event from a conversation that did not come from an ad' do
      conversation.update!(additional_attributes: {})

      expect_not_sent('whatsapp conversation without ctwa_clid')
    end

    it 'does not send a messaging event from a channel Meta does not take' do
      conversation.update!(inbox: create(:inbox, account: account, channel: create(:channel_api, account: account)))

      expect_not_sent('inbox channel not supported by business messaging')
    end
  end

  describe 'a Messenger conversation' do
    let(:fb_channel) { create(:channel_facebook_page, account: account, page_id: 'PAGE_1') }

    before do
      allow(Facebook::Messenger::Subscriptions).to receive(:subscribe).and_return(true)
      conversation.update!(inbox: create(:inbox, account: account, channel: fb_channel))
      stub_meta_success
    end

    it 'sends the page the conversation came through' do
      described_class.new(dispatch: dispatch).perform

      event = JSON.parse(captured[:body])['data'].first
      expect(event['messaging_channel']).to eq('messenger')
      expect(event['user_data']['page_id']).to eq('PAGE_1')
    end
  end

  describe 'each pixel with its own token' do
    let(:agency_pixel) do
      create(:marketing_pixel, marketing_integration: integration, pixel_id: '777666', access_token: 'EAAG_agency', status: :active)
    end
    let(:agency_dispatch) do
      create(:conversion_event_dispatch, account: account, conversion_event: conversion_event, conversation: conversation,
                                         provider: :meta_capi, marketing_pixel: agency_pixel)
    end

    it 'posts to the dispatch pixel with that pixel token and the shared event_id' do
      stub = stub_request(:post, %r{graph\.facebook\.com/v20\.0/777666/events})
             .with { |req| JSON.parse(req.body)['access_token'] == 'EAAG_agency' }
             .to_return(status: 200, body: '{"events_received":1}', headers: { 'Content-Type' => 'application/json' })

      described_class.new(dispatch: agency_dispatch).perform

      expect(stub).to have_been_requested
      expect(agency_dispatch.reload.payload.dig('data', 0, 'event_id')).to eq(dispatch.event_id)
    end
  end

  describe 'error handling' do
    # 5xx / network errors — Sidekiq retries, so we re-raise.
    it 'marks failed and re-raises on a 500 so Sidekiq retries' do
      stub_request(:post, /graph\.facebook\.com/).to_return(status: 500, body: '{"error":{"code":1,"message":"boom"}}',
                                                            headers: { 'Content-Type' => 'application/json' })

      expect { described_class.new(dispatch: dispatch).perform }.to raise_error(/transient error/)
      expect(dispatch.reload).to have_attributes(status: 'failed', attempts: 1)
    end

    # Invalid access token — no point retrying, mark permanent.
    it 'marks permanently_failed on Meta error code 190 (invalid access token)' do
      stub_request(:post, /graph\.facebook\.com/).to_return(status: 400,
                                                            body: '{"error":{"code":190,"message":"Invalid OAuth"}}',
                                                            headers: { 'Content-Type' => 'application/json' })

      expect { described_class.new(dispatch: dispatch).perform }.not_to raise_error
      expect(dispatch.reload.status).to eq('permanently_failed')
    end

    it 'marks permanently_failed on Meta error code 100 (invalid parameter / pixel)' do
      stub_request(:post, /graph\.facebook\.com/).to_return(status: 400,
                                                            body: '{"error":{"code":100,"message":"Invalid pixel"}}',
                                                            headers: { 'Content-Type' => 'application/json' })

      described_class.new(dispatch: dispatch).perform

      expect(dispatch.reload.status).to eq('permanently_failed')
    end
  end

  describe 'value of a funnel stage event' do
    let(:booked_stage) { create(:funnel_stage, name: 'Agendado', position: 3) }
    let(:conversion_event) do
      create(:conversion_event, account: account, name: 'Agendado', meta_event_name: 'QualifiedLead',
                                trigger_type: :funnel_stage_reached, trigger_config: { 'funnel_stage_id' => booked_stage.id })
    end

    before do
      create(:appointment, account: account, conversation: conversation, expected_amount_cents: 120_000)
      stub_meta_success
    end

    it 'sends the expected value of the appointment in BRL' do
      account.update!(average_ticket: 300, revenue_tracking_enabled: true)
      described_class.new(dispatch: dispatch).perform

      expect(JSON.parse(captured[:body])['data'].first['custom_data']).to eq('value' => 1200.0, 'currency' => 'BRL')
    end

    it 'sends no value when the account does not calculate revenue' do
      described_class.new(dispatch: dispatch).perform

      expect(JSON.parse(captured[:body])['data'].first).not_to have_key('custom_data')
    end
  end
end
