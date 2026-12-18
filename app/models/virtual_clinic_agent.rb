# One AI teammate of a clinic in Auris Agents. Clara, Helena and Luciano
# (`origin: auris`) are created from config/virtual_clinic/personas.yml by
# VirtualClinic::AgentProvisioner; the clinic creates its own (`origin: clinic`)
# on the Padrão plan. VirtualClinic::Persona reads these rows and falls back to
# the YAML. `who_can_talk` (clinic agents only) lists the base roles
# (`manager`, `agent`) that may talk to it; administrators always may.
class VirtualClinicAgent < ApplicationRecord
  KEY_FORMAT = /\A[a-z][a-z0-9_]{1,40}\z/

  belongs_to :account
  has_many :agent_skills, class_name: 'VirtualClinicAgentSkill', foreign_key: :agent_id, dependent: :destroy, inverse_of: :agent
  has_many :skills, through: :agent_skills
  has_many :threads, class_name: 'VirtualClinicThread', foreign_key: :agent_id, dependent: :destroy, inverse_of: :agent
  has_many :channel_agents, class_name: 'InternalChat::ChannelAgent', dependent: :destroy, inverse_of: :agent

  enum :origin, { auris: 0, clinic: 1 }

  validates :key, presence: true, format: { with: KEY_FORMAT }, uniqueness: { scope: :account_id }
  validates :name, presence: true, length: { maximum: 40 }
  validates :role, length: { maximum: 60 }
  # The job in the clinic, shown next to the name ("Clara · Recepção · IA"). The clinic's agents need one.
  validates :title, length: { maximum: 40 }
  validates :title, presence: true, if: :clinic?
  validates :scope, length: { maximum: 300 }
  validates :instructions, length: { maximum: 2000 }
  validate :clinic_key_not_reserved
  validate :clinic_text_allowed, if: :clinic?

  def as_json(*)
    { key: key, name: name, title: title, role: role, scope: scope, instructions: instructions, origin: origin, enabled: enabled,
      template: template, who_can_talk: who_can_talk, avatar: avatar, desk: desk, skill_ids: skills.map(&:id) }
  end

  # How the teammate shows as the sender of an internal chat message (T16). The
  # id never matches a person's, so the chat does not group it with anyone.
  def chat_sender_data
    persona = VirtualClinic::Persona.new(key, account: account)
    { id: "agent-#{id}", type: 'agent', is_ai: true, agent_key: key, name: persona.name, title: persona.title,
      origin: origin, avatar: persona.avatar, avatar_url: '', thumbnail: '' }
  end

  private

  # What the clinic writes follows the same rules as its skills (VirtualClinic::ContentGuard).
  def clinic_text_allowed
    text = [name, title, role, scope, instructions].join("\n")
    VirtualClinic::ContentGuard.problems(text).each { |kind| errors.add(:base, VirtualClinic::ContentGuard.message(kind)) }
  end

  def clinic_key_not_reserved
    errors.add(:key, :taken) if clinic? && VirtualClinic::Persona::KEYS.include?(key)
  end
end
