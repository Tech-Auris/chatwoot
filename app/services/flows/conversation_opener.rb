# Opens a conversation for a flow run that started on a contact without one
# (pipeline, scheduled, webhook) the first time a block must message the
# patient: in the given inbox, else the contact's last inbox, else the
# account's first WhatsApp inbox.
class Flows::ConversationOpener
  def initialize(contact, inbox_id = nil)
    @contact = contact
    @inbox_id = inbox_id
  end

  def perform
    inbox = pick_inbox
    raise ArgumentError, 'no inbox to open a conversation for the flow' if inbox.nil?

    contact_inbox = @contact.contact_inboxes.find_by(inbox: inbox) || ContactInboxBuilder.new(contact: @contact, inbox: inbox).perform
    raise ArgumentError, 'contact cannot be reached in this inbox' if contact_inbox.nil?

    ConversationBuilder.new(params: ActionController::Parameters.new({}), contact_inbox: contact_inbox).perform
  end

  private

  def pick_inbox
    account = @contact.account
    account.inboxes.find_by(id: @inbox_id) ||
      @contact.contact_inboxes.order(updated_at: :desc).first&.inbox ||
      account.inboxes.where(channel_type: 'Channel::Whatsapp').order(:id).first
  end
end
