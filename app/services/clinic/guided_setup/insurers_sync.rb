# Saves the guided setup's Convênios block (both sub-screens) across the active units, by name:
#   price_tables: [{ name, original_name, unit_ids }]  extra private tables (the "Particular" one is ensured in every unit)
#   insurers:     [{ name, original_name, all_plans, all_procedures, plans: [names], notes, unit_ids }]
# `all_procedures` = the insurer covers every procedure of the unit (exclusions are kept in the settings).
# An item in a unit left unmarked, or no longer sent, is deactivated, never deleted. A unit with no
# insurer is "private only" (insurance_acceptance none); with one, it takes the listed insurers.
class Clinic::GuidedSetup::InsurersSync
  include Clinic::GuidedSetup::ByName

  pattr_initialize :account, :params

  def perform
    ActiveRecord::Base.transaction do
      units.each { |unit| ensure_default_table(unit) }
      sync_tables
      sync_insurers
      units.each { |unit| update_acceptance(unit) }
    end
  end

  private

  def units
    @units ||= account.clinic_units.active.to_a
  end

  def items(key)
    Array(params[key]).map { |item| item.to_h.with_indifferent_access }
  end

  def ensure_default_table(unit)
    table = find_by_name(unit.price_tables, ClinicPriceTable::DEFAULT_NAME) || unit.price_tables.new(name: ClinicPriceTable::DEFAULT_NAME)
    table.update!(active: true)
  end

  def sync_tables
    kept = items(:price_tables).flat_map { |item| units.map { |unit| sync_table(unit, item) } }.compact
    deactivate(ClinicPriceTable.active.extra.where(clinic_unit: units).where.not(id: kept.map(&:id)))
  end

  def sync_table(unit, item)
    table = find_by_name(unit.price_tables, item[:original_name], item[:name])
    return table&.update!(active: false) && nil unless marked?(item, unit)

    (table || unit.price_tables.new).tap { |record| record.update!(name: item[:name].strip, active: true) }
  end

  def sync_insurers
    kept = items(:insurers).flat_map { |item| units.map { |unit| sync_insurer(unit, item) } }.compact
    deactivate(ClinicInsurer.active.where(clinic_unit: units).where.not(id: kept.map(&:id)))
  end

  def sync_insurer(unit, item)
    insurer = find_by_name(unit.insurers, item[:original_name], item[:name])
    return insurer&.update!(active: false) && nil unless marked?(item, unit)

    save_insurer(insurer || unit.insurers.new, item)
  end

  def save_insurer(insurer, item)
    insurer.update!(name: item[:name].strip, notes: item[:notes].to_s.strip.presence, plans_scope: item[:all_plans] ? 'all' : 'listed',
                    procedures_scope: item[:all_procedures] ? 'all' : 'listed', active: true)
    sync_plans(insurer, Array(item[:plans])) unless item[:all_plans]
    insurer
  end

  # Listed plans: the ones sent are active; the other plans taken before are deactivated.
  def sync_plans(insurer, names)
    names = names.map(&:strip).compact_blank.uniq(&:downcase)
    kept = names.map do |name|
      plan = find_by_name(insurer.plans, name) || insurer.plans.new(name: name)
      plan.tap { |record| record.update!(active: true, excluded: false, exclusion_reason: nil) }
    end
    deactivate(insurer.plans.active.where(excluded: false).where.not(id: kept.map(&:id)))
  end

  def update_acceptance(unit)
    acceptance = if unit.insurers.active.exists?
                   unit.insurance_acceptance == 'all' ? 'all' : 'listed'
                 else
                   'none'
                 end
    unit.update!(insurance_acceptance: acceptance)
  end
end
