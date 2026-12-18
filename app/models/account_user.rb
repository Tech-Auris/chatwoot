# == Schema Information
#
# Table name: account_users
#
#  id                       :bigint           not null, primary key
#  active_at                :datetime
#  auto_offline             :boolean          default(TRUE), not null
#  availability             :integer          default("online"), not null
#  role                     :integer          default("agent")
#  created_at               :datetime         not null
#  updated_at               :datetime         not null
#  account_id               :bigint
#  agent_capacity_policy_id :bigint
#  custom_role_id           :bigint
#  inviter_id               :bigint
#  user_id                  :bigint
#
# Indexes
#
#  index_account_users_on_account_id                (account_id)
#  index_account_users_on_agent_capacity_policy_id  (agent_capacity_policy_id)
#  index_account_users_on_custom_role_id            (custom_role_id)
#  index_account_users_on_user_id                   (user_id)
#  uniq_user_id_per_account_id                      (account_id,user_id) UNIQUE
#

class AccountUser < ApplicationRecord
  include Auditable
  auditable except: %i[active_at availability], label: ->(record) { record.user&.name }

  include AvailabilityStatusable

  belongs_to :account
  belongs_to :user
  belongs_to :inviter, class_name: 'User', optional: true
  belongs_to :access_profile, optional: true

  # A professional (Professional#user) signs in to their own agenda and patients only (ProfessionalAccess).
  enum role: { agent: 0, administrator: 1, manager: 2, professional: 3 }
  # Professional logins don't take conversations, so they stay out of the agent reports too.
  scope :reportable, -> { where.not(role: %i[administrator professional]).or(where(user_id: Conversation.ai_user_id)) }

  enum availability: { online: 0, offline: 1, busy: 2 }

  accepts_nested_attributes_for :account

  after_create_commit :notify_creation, :create_notification_setting, :add_to_public_internal_chat_channels
  before_save :drop_access_profile_of_other_role, if: :will_save_change_to_role?
  after_destroy :notify_deletion, :remove_user_from_account
  after_save :update_presence_in_redis, if: :saved_change_to_availability?
  after_update_commit :notify_feature_access_changed, if: -> { saved_change_to_role? || saved_change_to_access_profile_id? }

  validates :user_id, uniqueness: { scope: :account_id }
  # The job in the clinic ("Recepção"), shown in the Auris Agents Equipe list.
  validates :title, length: { maximum: 40 }

  def create_notification_setting
    setting = user.notification_settings.new(account_id: account.id)
    setting.selected_email_flags = []
    setting.selected_push_flags = [:push_conversation_assignment]
    setting.save!
  end

  def remove_user_from_account
    ::Agents::DestroyJob.perform_later(account, user)
  end

  def permissions
    return ['administrator'] if administrator?
    return %w[agent manager] if manager?
    return ['professional'] if professional?

    ['agent']
  end

  # The clinic professional record this login belongs to (only for the professional role).
  def linked_professional
    return unless professional?

    @linked_professional ||= account.professionals.find_by(user_id: user_id)
  end

  # Tells the member's open tabs to read what they may use again (FeatureAccess).
  def notify_feature_access_changed
    ActionCableBroadcastJob.perform_later([user.pubsub_token], 'feature_access.changed', { account_id: account_id })
  end

  def push_event_data
    {
      id: id,
      availability: availability,
      role: role,
      user_id: user_id
    }
  end

  private

  def notify_creation
    Rails.configuration.dispatcher.dispatch(AGENT_ADDED, Time.zone.now, account: account)
  end

  def notify_deletion
    Rails.configuration.dispatcher.dispatch(AGENT_REMOVED, Time.zone.now, account: account)
  end

  # A profile only applies to its base role: changing the role brings the member back to the
  # default of the new role. Administrators never carry a profile.
  def drop_access_profile_of_other_role
    self.access_profile_id = nil if access_profile && access_profile.base_role != role
  end

  def update_presence_in_redis
    OnlineStatusTracker.set_status(account.id, user.id, availability)
  end

  def add_to_public_internal_chat_channels
    return if professional?

    account.internal_chat_channels.where(channel_type: :public_channel).find_each do |channel|
      channel.channel_members.find_or_create_by!(user_id: user_id) do |m|
        m.role = administrator? ? :admin : :member
      end
    end
  end
end

AccountUser.prepend_mod_with('AccountUser')
AccountUser.include_mod_with('Audit::AccountUser')
AccountUser.include_mod_with('Concerns::AccountUser')
