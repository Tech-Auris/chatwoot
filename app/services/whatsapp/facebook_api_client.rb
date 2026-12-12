class Whatsapp::FacebookApiClient
  include Whatsapp::GraphRequestOptions

  BASE_URI = 'https://graph.facebook.com'.freeze

  def initialize(access_token = nil)
    @access_token = access_token
    @api_version = GlobalConfigService.load('WHATSAPP_API_VERSION', 'v22.0')
  end

  def exchange_code_for_token(code)
    response = HTTParty.get(
      "#{BASE_URI}/#{@api_version}/oauth/access_token",
      **GRAPH_REQUEST_OPTIONS,
      query: {
        client_id: GlobalConfigService.load('WHATSAPP_APP_ID', ''),
        client_secret: GlobalConfigService.load('WHATSAPP_APP_SECRET', ''),
        code: code
      }
    )

    handle_response(response, 'Token exchange failed')
  end

  def fetch_phone_numbers(waba_id)
    response = HTTParty.get(
      "#{BASE_URI}/#{@api_version}/#{waba_id}/phone_numbers",
      **GRAPH_REQUEST_OPTIONS,
      query: { access_token: @access_token }
    )

    handle_response(response, 'WABA phone numbers fetch failed')
  end

  def debug_token(input_token)
    response = HTTParty.get(
      "#{BASE_URI}/#{@api_version}/debug_token",
      **GRAPH_REQUEST_OPTIONS,
      query: {
        input_token: input_token,
        access_token: build_app_access_token
      }
    )

    handle_response(response, 'Token validation failed')
  end

  # Meta checks an appsecret_proof whenever a request carries one, so a proof made with a secret
  # from another app (or a mistyped one) is refused. That is the only way to know, before the
  # first webhook, that the secret will verify them.
  def app_secret_matches?(app_secret)
    response = HTTParty.get(
      "#{BASE_URI}/#{@api_version}/me",
      **GRAPH_REQUEST_OPTIONS,
      headers: request_headers,
      query: { fields: 'id', appsecret_proof: OpenSSL::HMAC.hexdigest('SHA256', app_secret.to_s, @access_token.to_s) }
    )
    response.success?
  end

  def register_phone_number(phone_number_id, pin)
    response = HTTParty.post(
      "#{BASE_URI}/#{@api_version}/#{phone_number_id}/register",
      **GRAPH_REQUEST_OPTIONS,
      headers: request_headers,
      body: { messaging_product: 'whatsapp', pin: pin.to_s }.to_json
    )

    handle_response(response, 'Phone registration failed')
  end

  def phone_number_verified?(phone_number_id)
    response = HTTParty.get(
      "#{BASE_URI}/#{@api_version}/#{phone_number_id}",
      **GRAPH_REQUEST_OPTIONS,
      headers: request_headers
    )

    data = handle_response(response, 'Phone status check failed')
    data['code_verification_status'] == 'VERIFIED'
  end

  WEBHOOK_DEFAULT_FIELDS = %w[messages smb_message_echoes].freeze

  def subscribe_waba_webhook(waba_id, callback_url, verify_token, subscribed_fields: WEBHOOK_DEFAULT_FIELDS)
    # Step 1: Subscribe app to WABA first (required before override)
    # Meta requires the app to be subscribed before using override_callback_uri
    # See: https://github.com/chatwoot/chatwoot/issues/13097
    subscribe_app_to_waba(waba_id)

    # Step 2: Override callback URL for this specific WABA
    override_waba_callback(waba_id, callback_url, verify_token, subscribed_fields: subscribed_fields)
  end

  def subscribe_app_to_waba(waba_id)
    response = HTTParty.post(
      "#{BASE_URI}/#{@api_version}/#{waba_id}/subscribed_apps",
      **GRAPH_REQUEST_OPTIONS,
      headers: request_headers
    )

    handle_response(response, 'App subscription to WABA failed')
  end

  def override_waba_callback(waba_id, callback_url, verify_token, subscribed_fields: WEBHOOK_DEFAULT_FIELDS)
    response = HTTParty.post(
      "#{BASE_URI}/#{@api_version}/#{waba_id}/subscribed_apps",
      **GRAPH_REQUEST_OPTIONS,
      headers: request_headers,
      body: {
        override_callback_uri: callback_url,
        verify_token: verify_token,
        subscribed_fields: subscribed_fields
      }.to_json
    )

    handle_response(response, 'Webhook callback override failed')
  end

  # Coexistence: asks Meta to push the WhatsApp Business app's contacts
  # (`smb_app_state_sync`) or chat history (`history`) through webhooks.
  # One-shot per onboarding, and only within 24h of it.
  def request_smb_app_data(phone_number_id, sync_type)
    response = HTTParty.post(
      "#{BASE_URI}/#{@api_version}/#{phone_number_id}/smb_app_data",
      **GRAPH_REQUEST_OPTIONS,
      headers: request_headers,
      body: { messaging_product: 'whatsapp', sync_type: sync_type }.to_json
    )

    handle_response(response, "SMB app data #{sync_type} request failed")
  end

  def unsubscribe_waba_webhook(waba_id)
    response = HTTParty.delete(
      "#{BASE_URI}/#{@api_version}/#{waba_id}/subscribed_apps",
      **GRAPH_REQUEST_OPTIONS,
      headers: request_headers
    )

    handle_response(response, 'Webhook unsubscription failed')
  end

  private

  def request_headers
    {
      'Authorization' => "Bearer #{@access_token}",
      'Content-Type' => 'application/json'
    }
  end

  def build_app_access_token
    app_id = GlobalConfigService.load('WHATSAPP_APP_ID', '')
    app_secret = GlobalConfigService.load('WHATSAPP_APP_SECRET', '')
    "#{app_id}|#{app_secret}"
  end

  def handle_response(response, error_message)
    raise Whatsapp::ApiError.from_response(response, message: "#{error_message}: #{response.body}") unless response.success?

    response.parsed_response
  end
end
