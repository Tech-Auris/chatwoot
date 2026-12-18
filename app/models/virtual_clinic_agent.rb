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

  enum :origin, { auris: 0, clinic: 1 }

  validates :key, presence: true, format: { with: KEY_FORMAT }, uniqueness: { scope: :account_id }
  validates :name, presence: true, length: { maximum: 40 }
  validates :role, length: { maximum: 60 }
  validates :scope, length: { maximum: 300 }
  validates :instructions, length: { maximum: 2000 }
  validate :clinic_key_not_reserved

  private

  def clinic_key_not_reserved
    errors.add(:key, :taken) if clinic? && VirtualClinic::Persona::KEYS.include?(key)
  end
end
