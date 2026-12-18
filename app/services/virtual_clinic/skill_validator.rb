# Checks a clinic skill before it is saved: only allowlisted tools, never a
# blocked one, short instructions, and nothing ContentGuard forbids.
class VirtualClinic::SkillValidator
  MAX_INSTRUCTIONS = 2000

  def initialize(skill)
    @skill = skill
  end

  def errors
    tool_errors + instruction_errors
  end

  private

  def tool_errors
    Array(@skill.tool_keys).filter_map do |tool|
      if VirtualClinic::ToolPolicy.blocked?(tool)
        I18n.t('virtual_clinic.skills.errors.blocked_tool', tool: tool)
      elsif !VirtualClinic::ToolPolicy.known?(tool)
        I18n.t('virtual_clinic.skills.errors.unknown_tool', tool: tool)
      end
    end
  end

  def instruction_errors
    text = [@skill.name, @skill.instructions].join("\n")
    errors = VirtualClinic::ContentGuard.problems(text).map { |kind| VirtualClinic::ContentGuard.message(kind) }
    errors << I18n.t('virtual_clinic.skills.errors.too_long', max: MAX_INSTRUCTIONS) if @skill.instructions.to_s.length > MAX_INSTRUCTIONS
    errors
  end
end
