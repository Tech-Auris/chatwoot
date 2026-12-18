# Which price applies for a professional in a unit, a procedure and a payer, as a state the AI,
# Agenda, Proposals and Billing read the same way:
#   1. the professional's exact line (the plan's line first, then the insurer's line);
#   2. private without a line: the procedure's own price state and base price;
#   3. insurer without a line that covers every procedure of the unit (minus its exclusions):
#      `covered`, nothing for the patient;
#   4. any other insurer without a line, or one the professional does not take: `not_covered`.
# Returns { state:, amount_cents:, notes: }.
class Pricing::ResolveService
  attr_reader :professional_unit, :procedure, :insurer, :plan

  def initialize(professional_unit:, procedure:, insurer: nil, plan: nil)
    @professional_unit = professional_unit
    @procedure = procedure
    @insurer = insurer
    @plan = plan
  end

  def perform
    return private_price if insurer.nil?
    return not_covered unless professional_unit.accepts?(insurer) && plan_taken?

    line = insurer_line
    return from_line(line) if line

    insurer.covers_by_unit_rule?(procedure) ? covered : not_covered
  end

  private

  # Reads the loaded prices when the caller preloaded them (the search indexer resolves many at once).
  def lines
    @lines ||= professional_unit.prices.select do |price|
      price.active? && price.clinic_procedure_id == procedure.id && price.clinic_insurer_id == insurer&.id
    end
  end

  # The plan's own line when the price differs for it, else the insurer's line.
  def insurer_line
    (plan && lines.find { |price| price.clinic_insurance_plan_id == plan.id }) || lines.find { |price| price.clinic_insurance_plan_id.nil? }
  end

  def private_price
    line = lines.first
    return from_line(line) if line

    { state: procedure.price_state, amount_cents: procedure.base_price_cents, notes: procedure.price_note }
  end

  def plan_taken?
    return true if plan.nil?
    return false if plan.excluded? || !plan.active?

    insurer.plans_scope == 'all' || insurer.plans.include?(plan)
  end

  def from_line(line)
    { state: line.price_state, amount_cents: line.amount_cents, notes: line.notes }
  end

  def covered
    { state: 'covered', amount_cents: nil, notes: nil }
  end

  def not_covered
    { state: 'not_covered', amount_cents: nil, notes: nil }
  end
end
