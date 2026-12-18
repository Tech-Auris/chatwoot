# The prefill of the guided setup's blocks 3–5 (Convênios, Procedimentos, Profissionais), read from
# the active records of the active units. The wizard works by name, like the Dashboard: the same
# insurer, price table or procedure in several units is one item with the ids of its units.
class Clinic::GuidedSetup::Catalog
  PROFESSIONAL_INCLUDES = [
    :specialties,
    { professional_units: [:insurer_rules, { prices: %i[clinic_procedure clinic_insurer clinic_insurance_plan clinic_price_table] },
                           { clinic_unit: [:price_tables, { insurers: :plans }] }] }
  ].freeze

  pattr_initialize :account

  def perform
    {
      private_only: units.any? && units.all? { |unit| unit.insurance_acceptance == 'none' },
      price_tables: price_tables,
      insurers: insurers,
      category_kinds: kinds.map { |kind| kind.slice(:id, :key, :name) },
      procedures: procedures,
      specialties: account.specialties.order(:name).map { |specialty| specialty.slice(:name, :pending_review) },
      professionals: professionals
    }
  end

  private

  def units
    @units ||= account.clinic_units.active.order(:created_at, :id)
                      .includes(:price_tables, insurers: :plans, procedures: [{ category: :kind }, { table_prices: :clinic_price_table },
                                                                              { coverages: %i[clinic_insurer clinic_insurance_plan] }])
                      .to_a
  end

  def unit_ids
    @unit_ids ||= units.map(&:id)
  end

  def kinds
    @kinds ||= ProcedureCategoryKind.active.where.not(key: Clinic::GuidedSetup::ProceduresSync::CUSTOM_KIND).order(:id)
  end

  # Groups the units' records by name (case-insensitive), keeping the first spelling.
  def grouped(records)
    records.group_by { |record| record.name.strip.downcase }.values
  end

  def active_of(association)
    units.flat_map { |unit| unit.public_send(association).select(&:active?) }
  end

  def price_tables
    tables = active_of(:price_tables).reject { |table| table.name.casecmp?(ClinicPriceTable::DEFAULT_NAME) }
    grouped(tables).map { |group| { name: group.first.name, unit_ids: group.map(&:clinic_unit_id).uniq } }
  end

  def insurers
    grouped(active_of(:insurers)).map do |group|
      {
        name: group.first.name, notes: group.filter_map(&:notes).first.to_s, unit_ids: group.map(&:clinic_unit_id).uniq,
        all_plans: group.any? { |insurer| insurer.plans_scope == 'all' },
        all_procedures: group.any? { |insurer| insurer.procedures_scope == 'all' }, plans: taken_plans(group)
      }
    end
  end

  def taken_plans(insurers)
    insurers.flat_map(&:plans).select { |plan| plan.active? && !plan.excluded? }.map(&:name).uniq(&:downcase)
  end

  def procedures
    grouped(active_of(:procedures)).map do |group|
      first = group.first
      first.slice(:name, :duration_minutes, :price_state, :base_price_cents, :ai_bookable, :requires_specific_professional).merge(
        notes: first.notes.to_s, unit_ids: group.map(&:clinic_unit_id).uniq, category: category_of(first),
        table_prices: table_prices_of(group), coverages: coverages_of(group)
      )
    end
  end

  def category_of(procedure)
    category = procedure.category
    return nil unless category
    return { kind_id: nil, name: category.name } if category.kind.key == Clinic::GuidedSetup::ProceduresSync::CUSTOM_KIND

    { kind_id: category.procedure_category_kind_id, name: category.kind.name }
  end

  def table_prices_of(group)
    prices = group.flat_map(&:table_prices).select { |price| price.clinic_price_table.active? }
    prices.uniq { |price| price.clinic_price_table.name.downcase }.map do |price|
      { table: price.clinic_price_table.name, price_state: price.price_state, amount_cents: price.amount_cents, active: price.active }
    end
  end

  def coverages_of(group)
    group.flat_map(&:coverages).select { |coverage| coverage.clinic_insurer.active? }
         .map { |coverage| { insurer: coverage.clinic_insurer.name, plan: coverage.clinic_insurance_plan&.name } }
         .uniq { |coverage| [coverage[:insurer].downcase, coverage[:plan]&.downcase] }
  end

  def professionals
    account.professionals.active.order(:created_at, :id).includes(PROFESSIONAL_INCLUDES).map { |professional| professional_payload(professional) }
  end

  def professional_payload(professional)
    links = professional.professional_units.select { |link| unit_ids.include?(link.clinic_unit_id) }
    {
      id: professional.id, prefix: professional.prefix.to_s, name: professional.name,
      specialties: professional.specialties.map(&:name).sort, unit_ids: links.map(&:clinic_unit_id),
      insurers: links.flat_map { |link| accepted_insurers(link) }.uniq(&:downcase),
      procedures: professional_procedures(links)
    }
  end

  def accepted_insurers(link)
    link.clinic_unit.insurers.select { |insurer| link.accepts?(insurer) }.map(&:name)
  end

  # Per procedure (by name): the extra tables the professional does NOT take and the plans they do.
  def professional_procedures(links)
    offered = extra_tables(links)
    links.flat_map(&:prices).select(&:active?).group_by { |price| price.clinic_procedure.name.downcase }.values.map do |rows|
      { name: rows.first.clinic_procedure.name, tables_off: offered - taken_tables(rows, offered), plans: plans_of(rows) }
    end
  end

  def taken_tables(rows, offered)
    taken = rows.filter_map(&:clinic_price_table).map { |table| table.name.downcase }
    offered.select { |name| taken.include?(name.downcase) }
  end

  def extra_tables(links)
    tables = links.flat_map { |link| link.clinic_unit.price_tables.select(&:active?) }.map(&:name)
    tables.reject { |name| name.casecmp?(ClinicPriceTable::DEFAULT_NAME) }.uniq(&:downcase)
  end

  def plans_of(rows)
    rows.select(&:clinic_insurer).map { |row| { insurer: row.clinic_insurer.name, plan: row.clinic_insurance_plan&.name } }.uniq
  end
end
