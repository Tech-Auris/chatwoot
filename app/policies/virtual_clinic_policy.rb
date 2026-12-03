# Clínica virtual: the page is released per account (`virtual_clinic_enabled`)
# and open to every role, since the internal chat lives in it. Who talks to
# each AI teammate is a capability of the access profile (`ai_team.<persona>`
# in FeatureAccess: managers yes, agents no, unless their profile says
# otherwise; administrators always). Without it the teammate is hidden, except
# Clara (the secretary), who stays on the map for everyone since she shows how
# the patients are being served. The editor and the team's settings are for
# administrators and managers. Talking also needs the AI assistant (MCP) on
# plus the clinic's own OpenAI key: one key for the whole AI team, never one
# per persona. Whether Clara is serving patients (her "Atendimento") is a
# different thing (the n8n secretary, our key; see VirtualClinic::StatusBuilder).
# A teammate the clinic turned off (VirtualClinic::Persona#enabled?) is hidden
# from everyone and nobody talks to it.
class VirtualClinicPolicy < ApplicationPolicy
  ALWAYS_VISIBLE = %w[secretary].freeze

  def show?
    account.virtual_clinic_enabled?
  end

  def ai_team_visible?
    show?
  end

  # The team's settings, its alerts and summaries (each one also needs access to the persona).
  def ai_team_manager?
    show? && (account_user.administrator? || account_user.manager?)
  end

  # Whether the access profile lets this member talk to the persona.
  def access?(persona)
    show? && enabled?(persona) && FeatureAccess.new(account).allows?(account_user, "ai_team.#{persona}")
  end

  def chat_with?(persona)
    access?(persona) && missing_requirement.nil?
  end

  def sees?(persona)
    show? && enabled?(persona) && (ALWAYS_VISIBLE.include?(persona.to_s) || access?(persona))
  end

  def update_settings?
    show? && account_user.administrator?
  end

  # The clinic editor (furniture, rooms, the AI team's names and looks).
  def update_layout?
    ai_team_manager?
  end

  def missing_requirement
    return 'mcp' unless account.mcp_enabled?
    return 'openai_key' if self.class.openai_api_key(account).blank?

    nil
  end

  def enabled?(persona)
    VirtualClinic::Persona.find!(persona, account: account).enabled?
  end

  def self.openai_api_key(account)
    account.hooks.find_by(app_id: 'openai', status: 'enabled')&.settings&.dig('api_key')
  end
end
