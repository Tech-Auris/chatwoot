# A person wrote in an internal chat channel (T16): each AI teammate mentioned
# in it (`[@Helena](mention://agent/manager/Helena)`) that is in the channel
# answers there, at most MAX per message. A message with no mention, or with
# only `@all`, stays between the people. Messages written by a teammate never
# get here (they are not created by InternalChat::MessageCreateService), so
# teammates never answer each other in a loop.
class VirtualClinic::ChannelMentions
  MAX = 3
  MENTION = %r{\(mention://agent/([a-z][a-z0-9_]*)/}

  def initialize(message)
    @message = message
  end

  def perform
    return [] unless answerable?

    agents.each { |agent| VirtualClinic::ChannelAnswerJob.perform_later(@message.id, agent.id) }
  end

  private

  def answerable?
    @message.sender.present? && @message.sender_agent_id.nil? && !@message.channel.dm? && keys.any? &&
      @message.account.virtual_clinic_enabled? && VirtualClinic::Plan.allows?(@message.account, 'channel_agents')
  end

  def keys
    @keys ||= @message.content.to_s.scan(MENTION).flatten.uniq
  end

  def agents
    VirtualClinicAgent.joins(:channel_agents)
                      .where(internal_chat_channel_agents: { internal_chat_channel_id: @message.internal_chat_channel_id }, key: keys)
                      .first(MAX)
  end
end
