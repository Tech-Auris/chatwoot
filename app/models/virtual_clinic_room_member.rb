# Who is in a room of Auris Agents (T16): a person of the account or an AI
# teammate (`agent_key`).
class VirtualClinicRoomMember < ApplicationRecord
  belongs_to :thread, class_name: 'VirtualClinicThread'
  belongs_to :user, optional: true

  validate { errors.add(:base, :invalid) if user_id.blank? == agent_key.blank? }
end
