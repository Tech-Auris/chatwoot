# How ready the clinic is for the secretary AI ("Prontidão da Auris nesta clínica"), shown in
# Configurações › Visão geral da clínica and in the "Cadastro essencial X de 4" pill. A port of the
# Dashboard's single completeness engine (lib/completude.ts), computed here instead of in the browser:
#
#   raw score = round(Σ(pct × weight) / Σ(weight) × 100)
#   locked    = some essential item is missing
#   score     = locked ? min(raw score, 40) : raw score
#
# The checks live in Clinic::Readiness::Scope, run once for the whole clinic and once per unit
# (only when there is more than one). Only active records of active units count.
class Clinic::Readiness
  DEFAULT_PLAN_LIMIT = 1
  # What the clinic's manager fills in: the AI identity is the Auris team's, so it locks the score
  # but stays out of the "X de 4".
  MANAGER_ESSENTIALS = %w[unit business_hours procedure professional].freeze
  AGENDA_TOOL = 'agenda_agent'.freeze

  # The plan's limit for `clinic_units` or `professionals` (Super Admin › Accounts › Clinic plan limits).
  def self.plan_limit(account, key)
    (account.limits || {}).stringify_keys[key].presence&.to_i || DEFAULT_PLAN_LIMIT
  end

  def initialize(account)
    @account = account
  end

  def as_json(*)
    clinic = scope(units, identity: true)
    manager_essentials = clinic[:essentials].select { |item| MANAGER_ESSENTIALS.include?(item[:key]) }

    clinic.merge(
      essential_progress: { done: manager_essentials.count { |item| item[:done] }, total: manager_essentials.size },
      units: units.size > 1 ? unit_breakdown : [],
      plan_usage: plan_usage
    )
  end

  private

  def scope(scope_units, identity: false)
    Clinic::Readiness::Scope.new(
      units: scope_units, professionals: professionals, profile: @account.account_ai_profile,
      agenda_tool: agenda_tool?, identity: identity
    ).as_json
  end

  def unit_breakdown
    breakdown = units.map do |unit|
      result = scope([unit])
      {
        id: unit.id, name: unit.name, score: result[:score], locked: result[:locked], band: result[:band],
        next_essential: result[:essentials].find { |item| !item[:done] }&.dig(:key),
        next_item: result[:items].find { |item| !item[:done] }&.slice(:key, :detail)
      }
    end
    breakdown.sort_by { |unit| [unit[:score], unit[:name].to_s.downcase] }
  end

  def plan_usage
    [
      { key: 'units', used: units.size, limit: self.class.plan_limit(@account, 'clinic_units') },
      { key: 'professionals', used: professionals.size, limit: self.class.plan_limit(@account, 'professionals') },
      { key: 'channels', used: @account.inboxes.count, limit: (@account.limits || {}).stringify_keys['inboxes'].presence&.to_i }
    ]
  end

  def agenda_tool?
    return @agenda_tool if defined?(@agenda_tool)

    @agenda_tool = @account.account_ai_tools.joins(:ai_tool).exists?(enabled: true, ai_tools: { key: AGENDA_TOOL, active: true })
  end

  def units
    @units ||= @account.clinic_units.active.order(:name)
                       .includes(:business_hours, :price_tables, :private_payment_methods, :insurers, :procedures).to_a
  end

  def professionals
    @professionals ||= @account.professionals.active
                               .includes(:specialties, professional_units: [:schedules, :prices, :insurer_rules, { clinic_unit: :insurers }]).to_a
  end
end
