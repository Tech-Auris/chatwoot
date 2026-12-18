# The insurer's entry in its unit: which plans are taken ("todos os planos, exceto…"), notes, plan
# notes and the professionals who take it. Plans have no entry of their own (R6).
class Clinic::SearchEntries::InsurerEntry
  include Clinic::SearchText

  attr_reader :insurer, :unit

  def initialize(insurer, unit)
    @insurer = insurer
    @unit = unit
  end

  def entry
    { entity_type: 'convenio', entity_id: insurer.id, clinic_unit_id: unit.id, titulo: insurer.name, texto: texto, refs: refs }
  end

  private

  def texto # rubocop:disable Metrics/AbcSize
    return "A unidade #{unit.name} não aceita mais o convênio #{insurer.name}." unless insurer.active?

    join_lines("Convênio #{insurer.name}, na unidade #{unit.name}", field('Planos aceitos', plans(insurer)), field('Observações', insurer.notes),
               bullets('Observações dos planos', active_plans.filter_map { |plan| "#{plan.name}: #{plan.notes}" if plan.notes.present? }),
               field('Profissionais que atendem', links.select { |link| link.accepts?(insurer) }.map { |link| person(link.professional) }),
               field('Profissionais que não atendem', excluded))
  end

  def links
    @links ||= unit.professional_units.select { |link| link.professional.active? }.sort_by { |link| link.professional.name }
  end

  def excluded
    links.filter_map do |link|
      rule = link.insurer_rules.find { |item| item.clinic_insurer_id == insurer.id && item.excluded? }
      "#{person(link.professional)} (#{rule.exclusion_reason})" if rule
    end
  end

  def active_plans
    insurer.plans.select(&:active?)
  end

  def refs
    { insurer_id: insurer.id, clinic_unit_id: unit.id, integration_code: insurer.integration_code, ans_code: insurer.ans_code,
      plans: active_plans.map { |plan| { id: plan.id, name: plan.name, integration_code: plan.integration_code }.compact } }.compact
  end
end
