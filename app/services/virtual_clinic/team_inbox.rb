# For the Auris Agents Equipe list: the last message and the unread answers
# of the person's current conversation with each AI teammate. A handful of
# queries for the whole team, never one per teammate.
class VirtualClinic::TeamInbox
  PREVIEW_LENGTH = 80

  def self.for(account:, user:)
    new(account, user).entries
  end

  def initialize(account, user)
    @account = account
    @user = user
  end

  # `{ teammate key => { last_message:, unread_count: } }`
  def entries
    last = last_messages
    unread = unread_counts
    threads.transform_values do |thread|
      { last_message: last[thread.id], unread_count: unread[thread.id] || 0 }
    end
  end

  private

  # The thread each teammate is talking in now (the latest top-level chat).
  def threads
    @threads ||= VirtualClinicThread.chat.includes(:agent)
                                    .where(account: @account, user: @user, parent_message_id: nil)
                                    .order(:created_at)
                                    .index_by(&:agent_key)
  end

  def thread_ids
    threads.values.map(&:id)
  end

  def last_messages
    VirtualClinicMessage.where(thread_id: thread_ids, status: :done)
                        .select('DISTINCT ON (thread_id) id, thread_id, role, content, created_at')
                        .order(:thread_id, id: :desc)
                        .to_h do |message|
      [message.thread_id, { role: message.role, preview: message.content.to_s.squish.truncate(PREVIEW_LENGTH),
                            created_at: message.created_at.to_i }]
    end
  end

  # The answers that came after the person last opened the conversation.
  def unread_counts
    VirtualClinicMessage.assistant.done.joins(:thread)
                        .where(thread_id: thread_ids)
                        .where('virtual_clinic_messages.created_at > COALESCE(virtual_clinic_threads.last_read_at, ' \
                               'virtual_clinic_threads.created_at)')
                        .group(:thread_id).count
  end
end
