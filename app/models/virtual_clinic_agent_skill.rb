class VirtualClinicAgentSkill < ApplicationRecord
  belongs_to :agent, class_name: 'VirtualClinicAgent'
  belongs_to :skill, class_name: 'VirtualClinicSkill'

  validates :skill_id, uniqueness: { scope: :agent_id }
end
