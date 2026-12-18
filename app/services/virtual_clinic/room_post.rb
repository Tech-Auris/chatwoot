# A person writes in a room (T16). An AI teammate answers only when it is
# mentioned (`@Helena`) and is in the room, and only if the person who wrote
# may talk to it (VirtualClinic::AgentAccess). A message with no mention
# stays between the people. Answers of AI teammates never mention anyone, so
# they never answer each other in a loop.
class VirtualClinic::RoomPost
  MAX_MENTIONS = 3
  MENTION = /@([[:alnum:]_]+)/

  def initialize(room, author, content)
    @room = room
    @author = author
    @content = content.to_s.strip
    @account = room.account
  end

  def perform
    message = @room.messages.create!(role: :user, status: :done, content: @content, author: @author)
    VirtualClinic::RoomBroadcast.new(@room).message(message)
    mentioned.each do |key|
      answer = @room.messages.create!(role: :assistant, status: :pending, agent_key: key)
      VirtualClinic::RoomBroadcast.new(@room).message(answer)
      VirtualClinic::RoomAnswerJob.perform_later(answer.id, message.id)
    end
    message
  end

  private

  def mentioned
    names = @content.scan(MENTION).flatten.map { |name| normalize(name) }
    return [] if names.empty?

    account_user = @account.account_users.find_by(user: @author)
    @room.room_members.where.not(agent_key: nil).pluck(:agent_key).select do |key|
      persona = VirtualClinic::Persona.find!(key, account: @account)
      names.intersect?([normalize(key), normalize(persona.name.split.first)]) && persona.enabled? &&
        VirtualClinic::AgentAccess.allows?(@account, account_user, key)
    end.first(MAX_MENTIONS)
  rescue ActiveRecord::RecordNotFound
    []
  end

  def normalize(text)
    I18n.transliterate(text.to_s).downcase
  end
end
