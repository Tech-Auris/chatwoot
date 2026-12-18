# What an AI teammate knows how to do: which MCP Auris tools it may use
# (`tool_keys`) and, for the clinic's own skills, how to do the task
# (`instructions`). Auris skills (`origin: auris`, no account) come from
# config/virtual_clinic/personas.yml and the clinic only reads them; the clinic
# writes its own on the Padrão plan, checked by VirtualClinic::SkillValidator.
# Every saved change bumps `version` and goes to the audit trail.
class VirtualClinicSkill < ApplicationRecord
  belongs_to :account, optional: true
  belongs_to :created_by, class_name: 'User', optional: true
  belongs_to :updated_by, class_name: 'User', optional: true
  has_many :agent_skills, class_name: 'VirtualClinicAgentSkill', foreign_key: :skill_id, dependent: :destroy, inverse_of: :skill
  has_many :agents, through: :agent_skills

  enum :origin, { auris: 0, clinic: 1 }

  validates :key, presence: true, uniqueness: { scope: :account_id }
  validates :name, presence: true, length: { maximum: 60 }
  validates :account, presence: true, if: :clinic?
  validate { VirtualClinic::SkillValidator.new(self).errors.each { |message| errors.add(:base, message) } if clinic? }

  scope :available_to, ->(account) { where(account_id: [nil, account.id]) }

  before_update :bump_version, if: -> { will_save_change_to_instructions? || will_save_change_to_tool_keys? }

  def as_json(*)
    { id: id, key: key, name: name, origin: origin, instructions: instructions, tool_keys: tool_keys, version: version,
      agent_keys: agents.map(&:key), updated_at: updated_at.to_i }
  end

  private

  def bump_version
    self.version += 1
  end
end
