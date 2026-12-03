# Who the conversation's contact is for the flow's "Quem entra" and the
# Condição "Histórico": new means no other conversation in the account and no
# message from the contact in this one before `before_message_id` (the message
# that started the flow), so a reopen is a returning contact.
class Flows::Audience
  def initialize(conversation, before_message_id: nil)
    @conversation = conversation
    @before_message_id = before_message_id
  end

  def new_contact?
    return false if @conversation.contact.conversations.where.not(id: @conversation.id).exists?

    earlier = @conversation.messages.incoming.where(private: false)
    earlier = earlier.where(id: ...@before_message_id) if @before_message_id
    earlier.none?
  end
end
