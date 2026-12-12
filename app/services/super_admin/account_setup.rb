# The "Follow-up" and "Configuração da IA" blocks of an account, turned into
# what gets stored. Shared by the Super Admin account form and the MCP write
# API (Api::V1::AurisAdmin::AccountSettingsController), so the same input
# always stores the same value. Takes the raw params: strings from the form,
# JSON types from the API.
class SuperAdmin::AccountSetup
  END_FLOW_FIELDS = %i[enabled wait_minutes summary_message escalation_message].freeze

  # `settings.follow_up`. Blank FUP inputs are dropped.
  def self.follow_up(params)
    follow_up = params.permit(steps: [], end_flow: END_FLOW_FIELDS)
    end_flow = follow_up[:end_flow] || {}
    {
      steps: Array(follow_up[:steps]).compact_blank.map(&:to_i),
      end_flow: {
        enabled: ActiveModel::Type::Boolean.new.cast(end_flow[:enabled]) == true,
        wait_minutes: end_flow[:wait_minutes].presence&.to_i,
        summary_message: end_flow[:summary_message].presence,
        escalation_message: end_flow[:escalation_message].presence
      }
    }
  end

  # `settings.ai_config`, cast by Account#ai_config=. nil when an account
  # without it (`stored` nil) would only get blanks and defaults: it stays
  # without it, so n8n keeps reading Supabase for it.
  def self.ai_config(params, stored)
    ai_config = params.permit(*Account::AI_CONFIG_FIELDS.keys, mensagens_fixas: [])
    return if stored.nil? && Account.cast_ai_config(ai_config) == Account.cast_ai_config({})

    ai_config.to_h
  end
end
