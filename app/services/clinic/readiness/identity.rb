# The AI identity check of the readiness (the Dashboard's "Identidade da assistente"): the five
# fields n8n turns into the prompt's Identity block, filled and not written in a way the AI would
# read wrong. A problem has the field, a code (blank / long / goal) and what the screen needs.
class Clinic::Readiness::Identity
  FIELDS = %i[assistant_name assistant_role objective scope restrictions].freeze
  ROLE_MAX_LENGTH = 45
  # A scope starting like this is the AI's objective, not the clinic's areas.
  GOAL_VERBS = %w[responder apresentar conduzir acolher realizar qualificar atender informar agendar auxiliar ajudar recepcionar
                  esclarecer encaminhar transferir coletar].freeze

  def initialize(profile)
    @profile = profile
  end

  def filled?
    FIELDS.all? { |field| field_filled?(field) }
  end

  def pct
    FIELDS.count { |field| problems.none? { |problem| problem[:field] == field } } / FIELDS.size.to_f
  end

  def problems
    @problems ||= FIELDS.reject { |field| field_filled?(field) }.map { |field| { field: field, code: 'blank' } } + text_problems
  end

  private

  def text_problems
    role = @profile&.assistant_role.to_s.strip
    first_scope_word = @profile&.scope.to_s.strip.downcase[/\A\p{L}+/]
    list = []
    list << { field: :assistant_role, code: 'long', length: role.length } if role.length > ROLE_MAX_LENGTH
    list << { field: :scope, code: 'goal' } if GOAL_VERBS.include?(first_scope_word)
    list
  end

  def field_filled?(field)
    value = @profile&.public_send(field)
    value.is_a?(Array) ? value.compact_blank.any? : value.present?
  end
end
