class Whatsapp::HealthService
  BASE_URI = 'https://graph.facebook.com'.freeze

  def initialize(channel)
    @channel = channel
    @access_token = channel.provider_config['api_key']
    @api_version = GlobalConfigService.load('WHATSAPP_API_VERSION', 'v22.0')
  end

  def fetch_health_status
    validate_channel!
    phone_data = fetch_phone_health_data
    # WABA-level status (account_review_status, business_verification_status)
    # lives on the business account object, not the phone number. Meta shows
    # "Conta desabilitada" on their UI when the WABA has been flagged /
    # declined / disabled by policy review, and the operator has no way to
    # know from our health page today because we only queried the phone.
    # Failures on this extra call must not break the page — the phone data
    # is still useful even when Meta refuses to answer the business call
    # (e.g. missing business_management scope on the token).
    health = phone_data.merge(fetch_business_account_health_data)
    @channel.update_health_summary!(health)
    health
  end

  private

  def validate_channel!
    raise ArgumentError, 'Channel is required' if @channel.blank?
    raise ArgumentError, 'API key is missing' if @access_token.blank?
    raise ArgumentError, 'Phone number ID is missing' if @channel.provider_config['phone_number_id'].blank?
  end

  def fetch_phone_health_data
    phone_number_id = @channel.provider_config['phone_number_id']

    response = HTTParty.get(
      "#{BASE_URI}/#{@api_version}/#{phone_number_id}",
      **Whatsapp::GraphRequestOptions::GRAPH_REQUEST_OPTIONS,
      query: {
        fields: health_fields,
        access_token: @access_token
      }
    )

    handle_response(response)
  rescue StandardError => e
    Rails.logger.error "[WHATSAPP HEALTH] Error fetching health data: #{e.message}"
    raise e
  end

  def fetch_business_account_health_data
    waba_id = @channel.provider_config['business_account_id']
    return {} if waba_id.blank?

    response = HTTParty.get(
      "#{BASE_URI}/#{@api_version}/#{waba_id}",
      **Whatsapp::GraphRequestOptions::GRAPH_REQUEST_OPTIONS,
      query: { fields: 'account_review_status,business_verification_status,owner_business_info', access_token: @access_token }
    )
    return log_and_return_empty("WABA fetch failed: #{response.code} - #{response.body}") unless response.success?

    data = response.parsed_response
    {
      account_review_status: data['account_review_status'],
      business_verification_status: data['business_verification_status'],
      # The business portfolio that owns the WABA, which Meta's screens (WhatsApp
      # Manager, payment settings) are addressed by.
      business_id: data.dig('owner_business_info', 'id')
    }.compact
  rescue StandardError => e
    log_and_return_empty("WABA fetch errored: #{e.message}")
  end

  def log_and_return_empty(message)
    Rails.logger.warn "[WHATSAPP HEALTH] #{message}"
    {}
  end

  def health_fields
    %w[
      id
      quality_rating
      status
      health_status
      messaging_limit_tier
      code_verification_status
      account_mode
      display_phone_number
      name_status
      verified_name
      webhook_configuration
      throughput
      last_onboarded_time
      platform_type
      certificate
    ].join(',')
  end

  def handle_response(response)
    unless response.success?
      error_message = "WhatsApp API request failed: #{response.code} - #{response.body}"
      Rails.logger.error "[WHATSAPP HEALTH] #{error_message}"
      prompt_reauthorization_on_lost_access(response)
      raise error_message
    end

    data = response.parsed_response
    format_health_response(data)
  end

  # The business took the number away from our app: 100/33 means the token no
  # longer sees the phone number (a coexistence number disconnected on the
  # phone, the WABA unshared), 190 means the token itself was revoked. Every
  # send fails from then on, so flag the inbox for reconnection (sidebar alert,
  # settings banner, email to admins) once instead of failing silently.
  def prompt_reauthorization_on_lost_access(response)
    error = response.parsed_response.is_a?(Hash) ? response.parsed_response['error'] : nil
    return if error.blank?

    lost_access = (error['code'] == 100 && error['error_subcode'] == 33) || error['code'] == 190
    return if !lost_access || @channel.reauthorization_required?

    @channel.prompt_reauthorization!
  end

  def format_health_response(response)
    {
      id: response['id'],
      display_phone_number: response['display_phone_number'],
      verified_name: response['verified_name'],
      name_status: response['name_status'],
      quality_rating: response['quality_rating'],
      # CONNECTED, FLAGGED, RESTRICTED, BANNED… — a banned number still has a
      # quality rating, so the page reads the ban from here.
      phone_status: response['status'],
      messaging_limit_tier: response['messaging_limit_tier'],
      account_mode: response['account_mode'],
      code_verification_status: response['code_verification_status'],
      webhook_configuration: response['webhook_configuration'],
      expected_webhook_url: build_expected_webhook_url,
      throughput: response['throughput'],
      last_onboarded_time: response['last_onboarded_time'],
      platform_type: response['platform_type'],
      certificate: response['certificate'],
      waba_id: @channel.provider_config['business_account_id'],
      # Overridden by the portfolio id from the WABA call when Meta answers it.
      business_id: @channel.provider_config['business_account_id']
    }.merge(send_health(response['health_status']))
  end

  # Meta's own answer to "can this number send now?", covering the number,
  # the WABA, the business and the app together. Unlike
  # `account_review_status`, a REJECTED review does not mean the number
  # stopped sending. The errors are the reasons Meta gives on the parts that
  # block or limit sending, with Meta's own fix, plus the notes it adds there
  # (e.g. a display name still waiting for approval).
  def send_health(health_status)
    entities = Array(health_status&.dig('entities')).reject { |entity| entity['can_send_message'] == 'AVAILABLE' }
    {
      can_send_message: health_status&.dig('can_send_message'),
      health_errors: entities.flat_map { |entity| sending_errors(entity) }
    }
  end

  # Voice calling (SIP, codes 138xxx) has its own errors on the same parts;
  # they say nothing about sending messages.
  def sending_errors(entity)
    errors = Array(entity['errors']).reject { |error| error['error_code'].to_s.start_with?('138') }
    notes = Array(entity['additional_info']).map { |info| { 'error_description' => info } }
    errors.map { |error| error.slice('error_code', 'error_description', 'possible_solution') } + notes
  end

  def build_expected_webhook_url
    frontend_url = ENV.fetch('FRONTEND_URL', nil)
    return nil if frontend_url.blank?

    "#{frontend_url}/webhooks/whatsapp/#{@channel.phone_number}"
  end
end
