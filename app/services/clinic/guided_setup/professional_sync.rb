# Saves one professional from the guided setup's Profissionais block (the modal's "Salvar profissional"):
#   { id, prefix, name, specialties: [names], unit_ids, insurers: [names],
#     procedures: [{ name, tables_off: [table names], plans: [{ insurer, plan }] }] }
# Found by id or by name (idempotent). A new specialty is created pending the Auris team's review.
# In each unit marked: the insurers taken (scope `all` when every insurer of the unit is marked) and
# a price line per procedure × (private price, each extra table not turned off, each plan). A line
# that exists keeps its price; one no longer marked is deactivated. A unit left unmarked loses the
# link only when it has no weekly schedule.
class Clinic::GuidedSetup::ProfessionalSync
  include Clinic::GuidedSetup::ByName

  pattr_initialize :account, :params

  def perform
    ActiveRecord::Base.transaction do
      @professional = find_professional
      create_pending_specialties
      @professional.assign_attributes(prefix: params[:prefix].presence, name: params[:name].to_s.strip, active: true)
      @professional.specialty_names = specialty_names
      @professional.save!
      sync_units
    end
    @professional
  end

  private

  def find_professional
    return account.professionals.find(params[:id]) if params[:id].present?

    account.professionals.find_by('lower(name) = ?', params[:name].to_s.strip.downcase) || account.professionals.new
  end

  def specialty_names
    Array(params[:specialties]).map(&:strip).compact_blank.uniq(&:downcase)
  end

  def create_pending_specialties
    specialty_names.each do |name|
      next if account.specialties.exists?(['lower(name) = ?', name.downcase])

      account.specialties.create!(name: name, pending_review: true)
    end
  end

  def unit_ids
    Array(params[:unit_ids]).map(&:to_i)
  end

  def sync_units
    @professional.professional_units.where.not(clinic_unit_id: unit_ids).includes(:schedules).find_each do |link|
      link.destroy! if link.schedules.empty?
    end
    account.clinic_units.active.where(id: unit_ids).find_each do |unit|
      link = @professional.professional_units.find_or_create_by!(clinic_unit: unit)
      sync_insurers(link, unit)
      sync_prices(link, unit)
    end
  end

  def insurer_names
    Array(params[:insurers]).map { |name| name.strip.downcase }
  end

  def sync_insurers(link, unit)
    insurers = unit.insurers.active.to_a
    marked = insurers.select { |insurer| insurer_names.include?(insurer.name.downcase) }
    if insurers.any? && marked.size == insurers.size
      link.replace_insurer_rules!([])
      link.update!(insurers_scope: 'all')
    else
      link.replace_insurer_rules!(marked.map { |insurer| { clinic_insurer_id: insurer.id } })
      link.update!(insurers_scope: 'listed')
    end
  end

  def sync_prices(link, unit)
    kept = Array(params[:procedures]).flat_map do |item|
      item = item.to_h.with_indifferent_access
      procedure = find_by_name(unit.procedures.active, item[:name])
      procedure ? lines_for(link, unit, procedure, item) : []
    end
    deactivate(link.prices.active.where.not(id: kept.map(&:id)))
  end

  def lines_for(link, unit, procedure, item)
    private_line = line(link, procedure, private_state(procedure))
    table_lines = tables_for(unit, procedure, Array(item[:tables_off])).map do |table, rule|
      line(link, procedure, table_state(procedure, rule), clinic_price_table: table)
    end
    plan_lines = Array(item[:plans]).filter_map { |plan| plan_line(link, unit, procedure, plan.to_h.with_indifferent_access) }
    [private_line, *table_lines, *plan_lines]
  end

  # The extra tables that apply to the procedure (not turned off in it) and the professional takes.
  def tables_for(unit, procedure, tables_off)
    off = tables_off.map { |name| name.strip.downcase }
    rules = procedure.table_prices.index_by(&:clinic_price_table_id)
    unit.price_tables.active.extra.filter_map do |table|
      rule = rules[table.id]
      next if off.include?(table.name.downcase) || rule&.active == false

      [table, rule]
    end
  end

  def plan_line(link, unit, procedure, plan)
    insurer = find_by_name(unit.insurers.active, plan[:insurer])
    return unless insurer && link.accepts?(insurer)

    plan_record = plan[:plan].present? ? find_by_name(insurer.plans.active, plan[:plan]) : nil
    return if plan[:plan].present? && plan_record.nil?

    line(link, procedure, { price_state: 'covered' }, clinic_insurer: insurer, clinic_insurance_plan: plan_record)
  end

  def private_state(procedure)
    return { price_state: 'amount', amount_cents: procedure.base_price_cents } if procedure.price_state == 'amount'

    { price_state: procedure.price_state == 'free' ? 'free' : 'on_request' }
  end

  def table_state(procedure, rule)
    return private_state(procedure) unless rule
    return { price_state: 'on_request' } if rule.price_state == 'on_request'

    { price_state: 'amount', amount_cents: rule.amount_cents }
  end

  # A line that exists keeps its own price (the professional's page may have changed it).
  def line(link, procedure, state, keys = {})
    keys = { clinic_insurer: nil, clinic_insurance_plan: nil, clinic_price_table: nil }.merge(keys)
    price = link.prices.find_or_initialize_by(clinic_procedure: procedure, **keys)
    price.assign_attributes(state) if price.new_record?
    price.active = true
    price.save!
    price
  end
end
