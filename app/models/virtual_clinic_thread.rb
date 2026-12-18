# == Schema Information
#
# Table name: virtual_clinic_threads
#
#  id                :bigint           not null, primary key
#  persona           :integer          not null
#  created_at        :datetime         not null
#  updated_at        :datetime         not null
#  account_id        :bigint           not null
#  parent_message_id :bigint
#  user_id           :bigint           not null
#
# Indexes
#
#  index_vc_threads_on_owner_and_persona              (account_id,user_id,persona,created_at)
#  index_virtual_clinic_threads_on_account_id         (account_id)
#  index_virtual_clinic_threads_on_parent_message_id  (parent_message_id)
#  index_virtual_clinic_threads_on_user_id            (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#  fk_rails_...  (parent_message_id => virtual_clinic_messages.id) ON DELETE => cascade
#  fk_rails_...  (user_id => users.id)
#
class VirtualClinicThread < ApplicationRecord
  belongs_to :account
  belongs_to :user
  # Set on the talk one AI teammate had with another to answer this message.
  belongs_to :parent_message, class_name: 'VirtualClinicMessage', optional: true
  # Set for a conversation with an agent the clinic created (no `persona`).
  belongs_to :agent, class_name: 'VirtualClinicAgent', optional: true
  has_many :messages, -> { order(:id) }, class_name: 'VirtualClinicMessage', foreign_key: :thread_id, dependent: :destroy,
                                         inverse_of: :thread

  enum :persona, { secretary: 0, manager: 1, marketing: 2 }
  # `room` (T16): a channel with people and AI teammates; `user` is who created it.
  enum :kind, { chat: 0, room: 1 }
  has_many :room_members, class_name: 'VirtualClinicRoomMember', foreign_key: :thread_id, dependent: :delete_all, inverse_of: :thread

  scope :rooms_of, ->(user) { room.where(id: VirtualClinicRoomMember.where(user: user).select(:thread_id)) }

  # The thread the user is talking in now for this teammate, opened on demand.
  def self.current_for(account:, user:, persona:)
    teammate = teammate(account, persona)
    chat.where(account: account, user: user, parent_message_id: nil, **teammate).order(:created_at).last ||
      create!(account: account, user: user, **teammate)
  end

  # The attributes naming the teammate of `key`: an Auris persona or a clinic agent.
  def self.teammate(account, key)
    return { persona: key.to_s } if personas.key?(key.to_s)

    { agent: account.virtual_clinic_agents.clinic.find_by!(key: key.to_s) }
  end

  # The key of the teammate in this conversation (persona or clinic agent).
  def agent_key
    persona || agent&.key
  end
end
