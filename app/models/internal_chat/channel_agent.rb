# An AI teammate of Auris Agents in an internal chat channel (T16). It answers
# there only when someone mentions it (VirtualClinic::ChannelMentions).
class InternalChat::ChannelAgent < ApplicationRecord
  self.table_name = 'internal_chat_channel_agents'

  belongs_to :channel, class_name: 'InternalChat::Channel', foreign_key: :internal_chat_channel_id, inverse_of: :channel_agents
  belongs_to :agent, class_name: 'VirtualClinicAgent', foreign_key: :virtual_clinic_agent_id, inverse_of: :channel_agents
  belongs_to :added_by, class_name: 'User', optional: true

  validates :virtual_clinic_agent_id, uniqueness: { scope: :internal_chat_channel_id }
  validate :same_account
  validate :not_a_dm

  private

  def same_account
    errors.add(:agent, :invalid) if agent && channel && agent.account_id != channel.account_id
  end

  def not_a_dm
    errors.add(:channel, :invalid) if channel&.dm?
  end
end
