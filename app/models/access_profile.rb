# A reusable set of choices over the FeatureAccess catalog, assigned to members of one account.
# It stores only what differs from its base role defaults, so a capability created later reaches
# every existing profile with the role default, without a data migration.
#
# Each account has one editable default profile per base role ("Gerente" and "Atendente"): a
# member without a profile of their own follows the default of their role.
class AccessProfile < ApplicationRecord
  include Auditable
  auditable label: ->(record) { record.name }

  belongs_to :account
  has_many :account_users, dependent: nil

  enum base_role: { agent: 0, manager: 2 }

  validates :name, presence: true, length: { maximum: 100 }
  validates :name, uniqueness: { scope: :account_id, case_sensitive: false }
  validates :base_role, presence: true
  validate :permissions_within_catalog
  validate :default_base_role_unchanged, on: :update

  scope :defaults, -> { where(default: true) }

  before_validation :drop_defaults
  before_destroy :release_members
  after_update_commit :notify_members, if: -> { saved_change_to_permissions? || saved_change_to_base_role? }

  # Creates the default profiles the account is missing. A bulk insert, so no history entry or
  # notification goes out for a profile that changes nobody's access.
  def self.ensure_defaults!(account)
    existing = account.access_profiles.defaults.pluck(:base_role)
    taken = account.access_profiles.pluck(Arel.sql('lower(name)'))
    rows = (FeatureAccess::BASE_ROLES - existing).map do |role|
      { account_id: account.id, base_role: base_roles[role], default: true, permissions: {}, name: default_name(account, role, taken) }
    end
    insert_all!(rows) if rows.any? # rubocop:disable Rails/SkipsModelValidations
  end

  def self.default_name(account, role, taken)
    locale = I18n.available_locales.include?(account.locale&.to_sym) ? account.locale : I18n.default_locale
    name = I18n.t("access_profiles.defaults.#{role}", locale: locale)
    taken.include?(name.downcase) ? I18n.t('access_profiles.defaults.taken_name', name: name, locale: locale) : name
  end

  # Whether any member of the account may get something other than the catalog defaults of their
  # role: someone holds a profile, or a default profile has choices of its own.
  def self.in_effect?(account)
    account.account_users.where.not(access_profile_id: nil).exists? || account.access_profiles.defaults.where.not(permissions: {}).exists?
  end

  # Who the profile applies to: its own members, plus, for a default profile, the members of its
  # role without a profile of their own.
  def members
    return account_users unless default?

    account.account_users.where(role: base_role, access_profile_id: [nil, id]).where.not(user_id: Conversation.ai_user_id)
  end

  private

  def default_base_role_unchanged
    errors.add(:base_role, :invalid) if default? && will_save_change_to_base_role?
  end

  def feature_access
    @feature_access ||= FeatureAccess.new(account)
  end

  # Values equal to the role default are not kept, so the default keeps following the catalog.
  def drop_defaults
    return unless account && base_role && permissions.is_a?(Hash)

    self.permissions = permissions.to_h.reject do |capability, value|
      feature_access.capabilities.key?(capability) && feature_access.default_for(base_role, capability) == value
    end
  end

  def permissions_within_catalog
    return errors.add(:permissions, :invalid) unless permissions.is_a?(Hash)

    permissions.each do |capability, value|
      next if [true, false].include?(value) && feature_access.grantable?(base_role, capability)

      errors.add(:permissions, :invalid, message: "#{capability} is not available for this profile")
    end
  end

  # One by one, so every member gets back to the role default with a history entry and their open
  # tabs are told (a bulk nullify would skip both).
  def release_members
    account_users.find_each { |account_user| account_user.update!(access_profile: nil) }
  end

  def notify_members
    members.includes(:user).find_each(&:notify_feature_access_changed)
  end
end
