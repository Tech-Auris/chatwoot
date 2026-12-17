# The aggregated price of a procedure in a unit (R6 and story 17th71zcpan item 3): one entry, with
# coverage in steps — who performs it, the private price, then each insurer with the plans it takes
# and the price as a state. A plan shows up only when its price differs; a price or insurer that
# changes per professional is spelled out ("com Dr. X: …; com os demais: …"). Prices come from
# Pricing::ResolveService, the same reading the Agenda and billing use. Nil when there is nothing to say.
class Clinic::SearchEntries::PriceEntry
  include Clinic::SearchText

  attr_reader :procedure, :unit, :performers

  def initialize(procedure, unit, performers)
    @procedure = procedure
    @unit = unit
    @performers = performers
  end

  def entry
    private_price = private_text
    insurers = insurer_lines
    return if private_price.nil? && insurers.empty?

    { entity_type: 'ppcp_preco', entity_id: procedure.id, clinic_unit_id: unit.id, titulo: "Preço: #{procedure.name}",
      texto: join_lines("Preço de #{procedure.name}, na unidade #{unit.name}", field('Realizado por', performer_names),
                        field('Particular', private_price), bullets('Convênios', insurers)),
      refs: refs }
  end

  private

  def performer_names
    performers.map { |link| person(link.professional) }
  end

  def private_text
    return price(procedure.price_state, procedure.base_price_cents, procedure.price_note) if performers.empty?

    by_professional(performers.map { |link| [person(link.professional), resolved(link)] })
  end

  def insurer_lines
    return [] if unit.insurance_acceptance == 'none' || performers.empty?

    insurers.map do |insurer|
      text = by_professional(performers.map { |link| [person(link.professional), resolved(link, insurer)] })
      ["#{with_plans(insurer)}: #{text}", *plan_lines(insurer)].join('; ')
    end
  end

  # Plans with a line of their own whose price differs from the insurer's for some professional.
  def plan_lines(insurer)
    plans_with_lines(insurer).filter_map do |plan|
      pairs = performers.map { |link| [person(link.professional), resolved(link, insurer, plan)] }
      next if performers.all? { |link| resolved(link, insurer, plan) == resolved(link, insurer) }

      "plano #{plan.name}: #{by_professional(pairs)}"
    end
  end

  def resolved(link, insurer = nil, plan = nil)
    result = Pricing::ResolveService.new(professional_unit: link, procedure: procedure, insurer: insurer, plan: plan).perform
    price(result[:state], result[:amount_cents], result[:notes])
  end

  def lines
    @lines ||= performers.flat_map { |link| link.prices.select { |line| line.active? && line.clinic_procedure_id == procedure.id } }
  end

  def insurers
    ids = lines.filter_map(&:clinic_insurer_id).uniq
    unit.insurers.select { |insurer| insurer.active? && ids.include?(insurer.id) }
  end

  def plans_with_lines(insurer)
    ids = lines.filter_map { |line| line.clinic_insurance_plan_id if line.clinic_insurer_id == insurer.id }.uniq
    insurer.plans.select { |plan| plan.active? && ids.include?(plan.id) }
  end

  def refs
    { procedure_id: procedure.id, clinic_unit_id: unit.id, integration_code: procedure.integration_code,
      professionals: performers.map { |link| { id: link.professional_id, integration_code: link.professional.integration_code }.compact },
      insurers: insurers.map { |insurer| { id: insurer.id, integration_code: insurer.integration_code }.compact } }.compact
  end
end
