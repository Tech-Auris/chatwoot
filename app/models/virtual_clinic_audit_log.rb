# The audit trail of Auris Agents: who (a person or an AI teammate) did what,
# and every refused attempt (a blocked tool, another account, a skill or
# memory that broke the rules, the rate limit). Written only through
# VirtualClinic::Audit; never edited.
class VirtualClinicAuditLog < ApplicationRecord
  belongs_to :account
  belongs_to :user, optional: true

  validates :action, presence: true

  scope :refused, -> { where(refused: true) }
end
