# The Auris skills (no account, read-only for the clinics): one per Auris
# persona, with the tools it has in config/virtual_clinic/personas.yml.
class VirtualClinic::SkillCatalog
  def self.key_for(persona)
    "#{persona}_padrao"
  end

  def self.sync!
    VirtualClinic::Persona::CONFIG.to_h do |persona, config|
      skill = VirtualClinicSkill.find_or_initialize_by(account_id: nil, key: key_for(persona))
      skill.update!(origin: :auris, name: config['skill_name'], tool_keys: config['tools'])
      [persona, skill]
    end
  end
end
