# The last top-level message of each channel, for the Equipe list of Auris
# Agents: who sent it, a short preview (no attachments) and when. One query
# for all the channels (DISTINCT ON), plus one for the senders' names.
class InternalChat::LastMessages
  PREVIEW_LENGTH = 80

  def self.for(channels)
    messages = InternalChat::Message
               .where(internal_chat_channel_id: channels.map(&:id), parent_id: nil)
               .select('DISTINCT ON (internal_chat_channel_id) id, internal_chat_channel_id, sender_id, content, ' \
                       'content_attributes, created_at')
               .order(:internal_chat_channel_id, created_at: :desc)
               .to_a
    names = User.where(id: messages.filter_map(&:sender_id)).pluck(:id, :name).to_h
    messages.to_h { |message| [message.internal_chat_channel_id, entry(message, names)] }
  end

  def self.entry(message, names)
    { sender_id: message.sender_id, sender_name: names[message.sender_id], preview: preview(message),
      created_at: message.created_at.to_i }
  end

  # Mentions as @Name and no markup, cut to PREVIEW_LENGTH. A deleted message has none.
  def self.preview(message)
    return '' if message.content_attributes&.dig('deleted')

    text = message.content.to_s.gsub(/\[@([^\]]*)\]\(mention:[^)]*\)/, '@\1').gsub(/\[([^\]]*)\]\([^)]*\)/, '\1')
    ActionController::Base.helpers.strip_tags(text).squish.truncate(PREVIEW_LENGTH)
  end
end
