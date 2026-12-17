# Saves the guided setup's Procedimentos block across the active units, by name:
#   procedures: [{ name, original_name, category: { kind_id } | { name }, unit_ids, notes, duration_minutes, ai_bookable,
#                  requires_specific_professional, price_state, base_price_cents,
#                  table_prices: [{ table, price_state, amount_cents, active }], coverages: [{ insurer, plan }] }]
# A catalog category is the unit's category of that kind; a new one is a "custom" category with the
# name typed. Each table without a row follows the private price. Coverages only count without a
# specific professional. A procedure no longer sent, or in a unit left unmarked, is deactivated.
class Clinic::GuidedSetup::ProceduresSync
  CUSTOM_KIND = 'custom'.freeze

  include Clinic::GuidedSetup::ByName

  pattr_initialize :account, :params

  def perform
    ActiveRecord::Base.transaction do
      kept = items.flat_map { |item| units.map { |unit| sync_in_unit(unit, item) } }.compact
      deactivate(ClinicProcedure.active.where(clinic_unit: units).where.not(id: kept.map(&:id)))
    end
  end

  private

  def units
    @units ||= account.clinic_units.active.to_a
  end

  def items
    Array(params[:procedures]).map { |item| item.to_h.with_indifferent_access }
  end

  def sync_in_unit(unit, item)
    procedure = find_by_name(unit.procedures, item[:original_name], item[:name])
    return procedure&.update!(active: false) && nil unless marked?(item, unit)

    procedure ||= unit.procedures.new
    procedure.update!(procedure_attributes(unit, item))
    sync_table_prices(unit, procedure, Array(item[:table_prices]))
    sync_coverages(unit, procedure, procedure.requires_specific_professional ? [] : Array(item[:coverages]))
    procedure
  end

  def procedure_attributes(unit, item)
    on_request = item[:price_state] == 'on_request'
    price_state = %w[on_request unset].include?(item[:price_state]) ? item[:price_state] : 'amount'
    {
      name: item[:name].strip, category: category(unit, item[:category] || {}), notes: item[:notes].to_s.strip.presence,
      duration_minutes: item[:duration_minutes].presence&.to_i, ai_bookable: !on_request && cast(item[:ai_bookable]),
      requires_specific_professional: cast(item[:requires_specific_professional]),
      price_state: price_state, base_price_cents: price_state == 'amount' ? item[:base_price_cents].to_i : nil, active: true
    }
  end

  def cast(value)
    ActiveModel::Type::Boolean.new.cast(value) || false
  end

  # A catalog kind, or a custom category by name; reactivated when it was turned off.
  def category(unit, category)
    category = category.to_h.with_indifferent_access
    record = if category[:kind_id].present?
               unit.procedure_categories.where(kind: ProcedureCategoryKind.find(category[:kind_id]), name: nil).first_or_initialize
             else
               custom_category(unit, category[:name].to_s.strip)
             end
    record.tap { |item| item.update!(active: true) }
  end

  def custom_category(unit, name)
    kind = ProcedureCategoryKind.find_or_create_by!(key: CUSTOM_KIND) { |record| record.name = 'Personalizada' }
    find_by_name(unit.procedure_categories.where(kind: kind), name) || unit.procedure_categories.new(kind: kind, name: name)
  end

  # Only the tables with their own rule get a row; the others follow the private price.
  def sync_table_prices(unit, procedure, rules)
    kept = rules.filter_map do |rule|
      rule = rule.to_h.with_indifferent_access
      table = find_by_name(unit.price_tables.active, rule[:table])
      next unless table

      row = procedure.table_prices.find_or_initialize_by(clinic_price_table: table)
      row.tap { |record| record.update!(price_state: rule[:price_state], amount_cents: rule[:amount_cents], active: rule.fetch(:active, true)) }
    end
    procedure.table_prices.where.not(id: kept.map(&:id)).destroy_all
  end

  def sync_coverages(unit, procedure, coverages)
    kept = coverages.filter_map do |coverage|
      coverage = coverage.to_h.with_indifferent_access
      insurer = find_by_name(unit.insurers.active, coverage[:insurer])
      next unless insurer

      plan = coverage[:plan].present? ? find_by_name(insurer.plans.active, coverage[:plan]) : nil
      next if coverage[:plan].present? && plan.nil?

      procedure.coverages.find_or_create_by!(clinic_insurer: insurer, clinic_insurance_plan: plan)
    end
    procedure.coverages.where.not(id: kept.map(&:id)).destroy_all
  end
end
