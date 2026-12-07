# When a post-sale message (ScheduledMessage#post_sale?) that is due may not go
# out yet: the next opening of the caixa when it is closed now (its hours may
# have changed since scheduling), or the next day's opening when the contact
# already got a post-sale message today, in any conversation or caixa. Nil when
# it can go now. Days count in the caixa's (or the account's) timezone.
class ScheduledMessages::SendWindow
  def initialize(scheduled_message)
    @scheduled_message = scheduled_message
    @inbox_id = scheduled_message.inbox_id
    @hours = V2::Reports::Home::BusinessHours.for_inbox(scheduled_message.inbox)
  end

  def postpone_to
    return unless @scheduled_message.post_sale?

    now = Time.current
    next_open = @hours.next_open_at(@inbox_id, now)
    return next_open if next_open > now

    local_now = now.in_time_zone(@hours.zone(@inbox_id))
    @hours.next_open_at(@inbox_id, local_now.tomorrow.beginning_of_day) if sent_to_contact_in?(local_now.all_day)
  end

  private

  def sent_to_contact_in?(day)
    ScheduledMessage.sent.post_sale
                    .where(conversation_id: @scheduled_message.conversation.contact.conversations.select(:id))
                    .joins(:message).exists?(messages: { created_at: day })
  end
end
