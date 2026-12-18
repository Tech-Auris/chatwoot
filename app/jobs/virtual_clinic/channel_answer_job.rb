# An AI teammate answers a mention in an internal chat channel (T16).
class VirtualClinic::ChannelAnswerJob < ApplicationJob
  queue_as :auris_agents

  def perform(message_id, agent_id)
    message = InternalChat::Message.find_by(id: message_id)
    agent = VirtualClinicAgent.find_by(id: agent_id)
    return if message.nil? || agent.nil?

    VirtualClinic::ChannelAnswer.new(message, agent).perform
  end
end
