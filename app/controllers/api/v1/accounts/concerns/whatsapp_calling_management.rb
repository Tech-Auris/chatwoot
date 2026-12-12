# Turns WhatsApp Cloud calling on and off for an inbox (admin only, see InboxPolicy).
module Api::V1::Accounts::Concerns::WhatsappCallingManagement
  extend ActiveSupport::Concern

  def enable_whatsapp_calling
    return unless ensure_whatsapp_calling_supported

    @inbox.channel.enable_voice_calling!
    head :ok
  rescue StandardError => e
    render_could_not_create_error(e.message)
  end

  def disable_whatsapp_calling
    return unless ensure_whatsapp_calling_supported

    @inbox.channel.disable_voice_calling!
    head :ok
  rescue StandardError => e
    render_could_not_create_error(e.message)
  end

  # Toggles only the inbound-calls flag. Saved with validate: false so WhatsApp's remote
  # credential re-check (validate_provider_config) can't reject a simple toggle.
  def set_inbound_calls
    return unless ensure_inbound_calls_supported

    channel = @inbox.channel
    channel.provider_config = (channel.provider_config || {}).merge(
      'inbound_calls_enabled' => ActiveModel::Type::Boolean.new.cast(params[:inbound_calls_enabled])
    )
    channel.save!(validate: false)
    @inbox.update_account_cache # bump the cache key so the cached inbox list refetches the flag
    head :ok
  rescue StandardError => e
    render_could_not_create_error(e.message)
  end

  private

  def ensure_whatsapp_calling_supported
    channel = @inbox.channel
    return true if channel.is_a?(Channel::Whatsapp) && channel.voice_calling_supported?

    render_could_not_create_error(I18n.t('errors.whatsapp.calls.not_supported'))
    false
  end

  def ensure_inbound_calls_supported
    return true if @inbox.channel.try(:voice_enabled?)

    render_could_not_create_error(I18n.t('errors.whatsapp.calls.not_enabled'))
    false
  end
end
