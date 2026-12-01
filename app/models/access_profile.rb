# A reusable set of choices over the FeatureAccess catalog, assigned to members of one account.
# It stores only what differs from its base role defaults, so a capability created later reaches
# every existing profile with the role default, without a data migration.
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

  before_validation :drop_defaults
  before_destroy :release_members
  after_update_commit :notify_members, if: -> { saved_change_to_permissions? || saved_change_to_base_role? }

  private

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
    account_users.includes(:user).find_each(&:notify_feature_access_changed)
  end
end
