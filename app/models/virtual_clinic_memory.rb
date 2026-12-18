# What an AI teammate of Auris Agents remembers: a fact about the clinic
# (`scope: clinic`, for the whole team) or about how one person likes things
# (`scope: user`). `agent_key` nil means every teammate uses it. Filled in by
# the AI itself in conversation (`lembrar`), by corrections and by hand. It
# never keeps patient data, keys or passwords (VirtualClinic::ContentGuard),
# and an account keeps at most AURIS_AGENTS_MAX_MEMORIES. Deleting only sets
# `deleted_at`, so the audit trail can point at it; deleted ones are never used.
class VirtualClinicMemory < ApplicationRecord
  MAX_LENGTH = 300

  belongs_to :account
  belongs_to :user, optional: true
  belongs_to :created_by, class_name: 'User', optional: true

  enum :scope, { clinic: 0, user: 1 }, prefix: :for
  enum :origin, { conversation: 0, correction: 1, manual: 2 }

  validates :text, presence: true, length: { maximum: MAX_LENGTH }
  validates :user, presence: true, if: :for_user?
  validate :text_allowed
  validate :within_limit, on: :create

  scope :active, -> { where(deleted_at: nil) }

  # What a teammate uses when talking to `user`: the clinic's facts and the
  # person's own, for every teammate or for this one, newest first.
  def self.relevant(account:, user:, agent_key:)
    account.virtual_clinic_memories.active.where(agent_key: [nil, agent_key])
           .where(scope: :clinic).or(account.virtual_clinic_memories.active.where(agent_key: [nil, agent_key], scope: :user, user: user))
           .order(updated_at: :desc)
  end

  def as_json(*)
    { id: id, text: text, scope: scope, agent_key: agent_key, origin: origin, user_id: user_id,
      created_by: created_by&.available_name, updated_at: updated_at.to_i }
  end

  private

  def text_allowed
    VirtualClinic::ContentGuard.problems(text).each { |kind| errors.add(:text, VirtualClinic::ContentGuard.message(kind)) }
  end

  def within_limit
    return if account.nil? || account.virtual_clinic_memories.active.count < VirtualClinic::Limits.memories

    errors.add(:base, I18n.t('virtual_clinic.memories.errors.limit', max: VirtualClinic::Limits.memories))
  end
end
