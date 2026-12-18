# "Enviar no WhatsApp": posts the proposal's link in the patient's conversation as an outgoing
# message of the member, through the normal message flow. Outside the 24h window (or without a
# conversation) it raises CannotSend and the team copies the link instead (`copy_link`), which
# also counts as sent. The patient needs a phone: its last 4 digits unlock the page.
class Quotes::SendService
  class CannotSend < StandardError; end

  def initialize(quote:, user:, conversation: nil)
    @quote = quote
    @user = user
    @conversation = conversation || quote.conversation || latest_conversation
  end

  def perform
    ensure_phone!
    raise CannotSend, I18n.t('errors.quotes.outside_window') unless @conversation&.can_reply?

    Messages::MessageBuilder.new(@user, @conversation, { content: message_content }).perform
    @quote.transition!(:sent, actor: @user, metadata: { conversation_id: @conversation.id }, sent_at: Time.current, conversation: @conversation)
  end

  def copy_link
    ensure_phone!
    @quote.transition!(:sent, actor: @user, event: 'link_copied', sent_at: Time.current)
  end

  private

  def ensure_phone!
    raise CannotSend, I18n.t('errors.quotes.no_phone') if @quote.phone_last4.length < 4
  end

  def latest_conversation
    contact_id = @quote.patient.contact_id
    contact_id && @quote.account.conversations.where(contact_id: contact_id).order(last_activity_at: :desc).first
  end

  def message_content
    I18n.with_locale(@quote.account.locale) do
      I18n.t('quotes.message', name: @quote.patient.display_name.to_s.split.first, number: @quote.display_number,
                               clinic: @quote.account.name, url: @quote.public_url)
    end
  end
end
