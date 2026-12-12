require 'rails_helper'

RSpec.describe Whatsapp::HealthService do
  # Factory forces default provider_config with phone_number_id='123456789'
  # and business_account_id='123456789'. Rebind here so tests read stable
  # ids instead of hardcoding the same string twice.
  let(:phone_number_id) { '123456789' }
  let(:waba_id) { '123456789' }
  let(:channel) do
    create(:channel_whatsapp,
           provider: 'whatsapp_cloud',
           validate_provider_config: false,
           sync_templates: false)
  end
  let(:service) { described_class.new(channel) }

  let(:phone_response_body) do
    {
      id: 'phone-123',
      display_phone_number: '+55 51 9273-3008',
      verified_name: 'Leger POA',
      name_status: 'APPROVED',
      quality_rating: 'GREEN',
      status: 'BANNED',
      messaging_limit_tier: 'TIER_UNKNOWN',
      account_mode: 'LIVE',
      code_verification_status: 'VERIFIED',
      webhook_configuration: {},
      health_status: {
        can_send_message: 'BLOCKED',
        entities: [
          { entity_type: 'PHONE_NUMBER', id: 'phone-123', can_send_message: 'LIMITED',
            errors: [{ error_code: 138_024, error_description: 'WhatsApp Business calling cannot use SIP because it is not enabled' }],
            additional_info: ['Your display name has not been approved yet.'] },
          { entity_type: 'WABA', id: '123456789', can_send_message: 'BLOCKED',
            errors: [{ error_code: 141_010, error_description: 'The Business has not passed business verification.',
                       possible_solution: 'Visit business settings and start or resolve the business verification request.' }] },
          { entity_type: 'APP', id: 'app-1', can_send_message: 'AVAILABLE',
            errors: [{ error_code: 138_025, error_description: 'This app cannot use SIP for WhatsApp Business calling' }] }
        ]
      }
    }.to_json
  end

  before do
    # Phone endpoint asks for the full field set below — WABA asks for a
    # different `fields` list, so query matchers separate the two even
    # though the factory reuses `123456789` as both ids.
    stub_request(:get, %r{graph.facebook.com/.+/#{phone_number_id}})
      .with(query: hash_including(fields: /quality_rating/))
      .to_return(status: 200, body: phone_response_body, headers: { 'Content-Type' => 'application/json' })
  end

  describe '#fetch_health_status' do
    # Real support case: operator saw "Conta desabilitada" in the Meta
    # Business Manager but the AurisChat health page was silent. That
    # signal lives on the WABA (`account_review_status`), not the phone
    # number, so we now hit a second endpoint and merge the WABA fields
    # into the same response payload.
    it 'merges the WABA account_review_status + business_verification_status into the payload' do
      stub_request(:get, %r{graph.facebook.com/.+/#{waba_id}})
        .with(query: hash_including(fields: 'account_review_status,business_verification_status,owner_business_info'))
        .to_return(
          status: 200,
          body: { account_review_status: 'FLAGGED', business_verification_status: 'verified' }.to_json,
          headers: { 'Content-Type' => 'application/json' }
        )

      result = service.fetch_health_status

      expect(result[:display_phone_number]).to eq('+55 51 9273-3008')
      expect(result[:account_review_status]).to eq('FLAGGED')
      expect(result[:business_verification_status]).to eq('verified')
    end

    it 'returns the business portfolio that owns the WABA as business_id' do
      stub_request(:get, %r{graph.facebook.com/.+/#{waba_id}})
        .with(query: hash_including(fields: 'account_review_status,business_verification_status,owner_business_info'))
        .to_return(status: 200, body: { owner_business_info: { id: '987654321', name: 'Clínica' } }.to_json,
                   headers: { 'Content-Type' => 'application/json' })

      result = service.fetch_health_status

      expect(result[:business_id]).to eq('987654321')
      expect(result[:waba_id]).to eq(waba_id)
      expect(channel.reload.provider_connection.dig('health', 'business_id')).to eq('987654321')
    end

    it 'returns the number status, which is where Meta says it is banned' do
      stub_request(:get, %r{graph.facebook.com/.+/#{waba_id}})
        .with(query: hash_including(fields: 'account_review_status,business_verification_status,owner_business_info'))
        .to_return(status: 200, body: {}.to_json, headers: { 'Content-Type' => 'application/json' })

      result = service.fetch_health_status

      expect(result).to include(quality_rating: 'GREEN', phone_status: 'BANNED')
    end

    # The "Via:" picker and the inbox grid read this instead of calling Meta.
    it 'keeps the quality and account status on the channel for the inbox badges' do
      stub_request(:get, %r{graph.facebook.com/.+/#{waba_id}})
        .with(query: hash_including(fields: 'account_review_status,business_verification_status,owner_business_info'))
        .to_return(status: 200, body: { account_review_status: 'APPROVED' }.to_json, headers: { 'Content-Type' => 'application/json' })

      service.fetch_health_status

      expect(channel.reload.provider_connection['health'])
        .to include('quality_rating' => 'GREEN', 'phone_status' => 'BANNED', 'account_review_status' => 'APPROVED',
                    'can_send_message' => 'BLOCKED')
      expect(channel.provider_connection_data[:health]).to include('quality_rating' => 'GREEN')
    end

    # Meta's `health_status` is what says whether the number can send; a
    # rejected account review alone does not stop it.
    it 'returns whether Meta lets the number send, with the reason and the fix Meta gives' do
      stub_request(:get, %r{graph.facebook.com/.+/#{waba_id}})
        .with(query: hash_including(fields: 'account_review_status,business_verification_status,owner_business_info'))
        .to_return(status: 200, body: { account_review_status: 'REJECTED' }.to_json, headers: { 'Content-Type' => 'application/json' })

      result = service.fetch_health_status

      expect(result[:can_send_message]).to eq('BLOCKED')
      # Calling (SIP) errors say nothing about sending messages, so they are left out.
      expect(result[:health_errors].pluck('error_description')).to eq(
        ['Your display name has not been approved yet.', 'The Business has not passed business verification.']
      )
    end

    it 'still returns the phone health data when the WABA call fails' do
      stub_request(:get, %r{graph.facebook.com/.+/#{waba_id}})
        .with(query: hash_including(fields: 'account_review_status,business_verification_status,owner_business_info'))
        .to_return(status: 400, body: { error: { message: 'missing scope' } }.to_json)

      result = service.fetch_health_status

      expect(result[:display_phone_number]).to eq('+55 51 9273-3008')
      expect(result).not_to have_key(:account_review_status)
    end

    it 'skips the WABA call when business_account_id is not configured' do
      channel.provider_config.delete('business_account_id')
      channel.save!

      result = service.fetch_health_status

      expect(result[:display_phone_number]).to eq('+55 51 9273-3008')
      expect(result).not_to have_key(:account_review_status)
      expect(WebMock).not_to have_requested(:get, %r{graph.facebook.com/.+/#{waba_id}})
        .with(query: hash_including(fields: 'account_review_status,business_verification_status,owner_business_info'))
    end

    # Real support case: two coexistence numbers lost the WABA on Meta's side
    # and every send failed for days while the inbox still looked healthy.
    context 'when Meta no longer lets the app reach the number' do
      def stub_phone_error(code, subcode = nil)
        stub_request(:get, %r{graph.facebook.com/.+/#{phone_number_id}})
          .with(query: hash_including(fields: /quality_rating/))
          .to_return(status: 400, body: { error: { message: "Object with ID '#{phone_number_id}' does not exist", code: code,
                                                   error_subcode: subcode }.compact }.to_json,
                     headers: { 'Content-Type' => 'application/json' })
      end

      it 'flags the inbox for reconnection and emails the admins once' do
        stub_phone_error(100, 33)

        expect do
          2.times { expect { described_class.new(channel).fetch_health_status }.to raise_error(RuntimeError) }
        end.to have_enqueued_mail(AdministratorNotifications::ChannelNotificationsMailer, :whatsapp_disconnect).once

        expect(channel.reauthorization_required?).to be(true)
      end

      it 'flags the inbox when the token was revoked' do
        stub_phone_error(190)

        expect { service.fetch_health_status }.to raise_error(RuntimeError)
        expect(channel.reauthorization_required?).to be(true)
      end

      it 'does not flag the inbox on any other Meta error' do
        stub_phone_error(1)

        expect { service.fetch_health_status }.to raise_error(RuntimeError)
        expect(channel.reauthorization_required?).to be(false)
      end
    end
  end

  # Webmock answers instantly, so the ceiling is asserted on the calls themselves.
  describe 'the ceiling on the health reads' do
    it 'passes the wait ceiling and turns off the retry on both Graph calls' do
      allow(HTTParty).to receive(:get).and_return(
        instance_double(HTTParty::Response, success?: true, parsed_response: { 'id' => phone_number_id })
      )

      service.fetch_health_status

      expect(HTTParty).to have_received(:get).with(anything, hash_including(timeout: 10, max_retries: 0)).twice
    end
  end
end
