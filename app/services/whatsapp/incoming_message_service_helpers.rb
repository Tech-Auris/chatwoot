module Whatsapp::IncomingMessageServiceHelpers
  def download_attachment_file(attachment_payload)
    Down.download(inbox.channel.media_url(attachment_payload[:id]), headers: inbox.channel.api_headers)
  end

  def conversation_params
    {
      account_id: @inbox.account_id,
      inbox_id: @inbox.id,
      contact_id: @contact.id,
      contact_inbox_id: @contact_inbox.id
    }
  end

  def processed_params
    @processed_params ||= params
  end

  def account
    @account ||= inbox.account
  end

  def message_type
    messages_data.first[:type]
  end

  def message_content(message)
    # TODO: map interactive messages back to button messages in chatwoot
    message.dig(:text, :body) ||
      message.dig(:button, :text) ||
      interactive_content(message[:interactive]) ||
      message.dig(:system, :body) ||
      message.dig(:name, :formatted_name) ||
      message.dig(:reaction, :emoji)
  end

  # Button and list replies carry a title. A WhatsApp Flow reply (e.g. the form of a
  # Click-to-WhatsApp ad) carries its answers as a JSON string: render "field: value" lines.
  def interactive_content(interactive)
    return if interactive.blank?
    return interactive.dig(:button_reply, :title) || interactive.dig(:list_reply, :title) if interactive[:nfm_reply].blank?

    answers = JSON.parse(interactive.dig(:nfm_reply, :response_json).to_s).except('flow_token').compact_blank
    answers.map { |field, value| "#{field}: #{value}" }.join("\n").presence || interactive.dig(:nfm_reply, :body)
  rescue JSON::ParserError
    interactive.dig(:nfm_reply, :body)
  end

  def file_content_type(file_type)
    return :image if %w[image sticker].include?(file_type)
    return :audio if %w[audio voice].include?(file_type)
    return :video if ['video'].include?(file_type)
    return :location if ['location'].include?(file_type)
    return :contact if ['contacts'].include?(file_type)

    :file
  end

  # `unsupported` is intentionally NOT in this list — coexistence
  # webhooks for `type: unsupported` (Meta error code 131060) need to
  # flow through so we can persist a placeholder message (see
  # `incoming_message_base_service.rb#unsupported_message?`). Upstream
  # PR #14547 removed it on their side; Tech-Auris keeps `reaction` out
  # too because we handle reaction removal separately below.
  def unprocessable_message_type?(message_type)
    %w[ephemeral request_welcome].include?(message_type)
  end

  def reaction_removal?
    message_type == 'reaction' && messages_data.first.dig(:reaction, :emoji).blank?
  end

  def processed_waid(waid)
    Whatsapp::PhoneNumberNormalizationService.new(inbox).normalize_and_find_contact_by_provider(waid, :cloud)
  end

  def error_webhook_event?(message)
    message.key?('errors')
  end

  def log_error(message)
    Rails.logger.warn "Whatsapp Error: #{message['errors'][0]['title']} - contact: #{message['from']}"
  end

  def process_in_reply_to(message)
    @in_reply_to_external_id = message['context']&.[]('id')
    @in_reply_to_external_id = message.dig(:reaction, :message_id) if message[:type] == 'reaction'
  end

  def find_message_by_source_id(source_id)
    return unless source_id

    # find_by would add the default_scope ORDER BY created_at plus LIMIT 1, which can make the generic plan walk
    # index_messages_on_created_at. Without ORDER BY/LIMIT the (inbox_id, source_id) lookup returns one row
    # (rarely two), and the oldest is picked in Ruby, as before.
    @message = inbox.messages.unscope(:order).where(source_id: source_id).to_a.min_by { |message| [message.created_at, message.id] }
  end

  def message_under_process?
    key = format(Redis::RedisKeys::MESSAGE_SOURCE_KEY, id: "#{inbox.id}_#{messages_data.first[:id]}")
    Redis::Alfred.get(key)
  end

  def acquire_message_processing_lock
    return false if messages_data.blank?

    key = format(Redis::RedisKeys::MESSAGE_SOURCE_KEY, id: "#{inbox.id}_#{messages_data.first[:id]}")
    Redis::Alfred.set(key, true, nx: true, ex: 1.day)
  end

  def clear_message_source_id_from_redis
    key = format(Redis::RedisKeys::MESSAGE_SOURCE_KEY, id: "#{inbox.id}_#{messages_data.first[:id]}")
    ::Redis::Alfred.delete(key)
  end

  # Lock by contact phone to prevent race conditions when multiple messages
  # from the same contact arrive simultaneously (e.g., WhatsApp albums).
  # Without this, each message could create its own conversation.
  def with_contact_lock(phone, timeout: 5.seconds)
    raise ArgumentError, 'A block is required for with_contact_lock' unless block_given?
    return yield if phone.blank?

    key = "WHATSAPP::CONTACT_LOCK::#{inbox.id}_#{phone}"
    start_time = Time.now.to_i
    lock_acquired = false

    while (Time.now.to_i - start_time) < timeout
      if Redis::Alfred.set(key, 1, nx: true, ex: timeout)
        lock_acquired = true
        break
      end

      sleep(0.1)
    end

    raise Timeout::Error, "Timeout acquiring contact lock for #{phone}" unless lock_acquired

    yield
  ensure
    Redis::Alfred.delete(key) if lock_acquired
  end
end
