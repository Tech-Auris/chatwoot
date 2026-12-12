# Deletes what came in while the delinquency ladder held a suspended account:
# the messages created since the suspension (attachments go with them), the
# conversations left without any message, and the contacts created since then
# that have no conversation left. Nothing older is touched.
#
# Returns the counts, for the account's billing history.
class Billing::SuspendedMessagesPurgeService
  def initialize(account:, since:)
    @account = account
    @since = since
  end

  def perform
    messages = @account.messages.where(created_at: @since..)
    conversation_ids = messages.reorder(nil).distinct.pluck(:conversation_id)
    { messages: destroy_all(messages),
      conversations: destroy_all(emptied_conversations(conversation_ids)),
      contacts: destroy_all(@account.contacts.where(created_at: @since..).where.not(id: @account.conversations.select(:contact_id))) }
  end

  private

  def emptied_conversations(ids)
    @account.conversations.where(id: ids).where.not(id: Message.where(conversation_id: ids).select(:conversation_id))
  end

  def destroy_all(scope)
    scope.find_each.count(&:destroy!)
  end
end
