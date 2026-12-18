# The professionals part of the Dashboard import. The Dashboard keeps one `profissional` row per unit;
# Rails keeps one profile per person (joined by name inside the clinic) with a ProfessionalUnit per
# unit carrying the schedule, the insurers taken there and the prices (PPCP).
#
# PPCP lines with the same price in every plan become one line without a plan; a plan keeps its own
# line only when its price differs. Lines without a professional have no place in Rails and are
# reported for review.
class DashboardMigration::ProfessionalsImport
  include DashboardMigration::Values

  delegate :account, :data, :report, :persist, :units, :insurers, :plans, :private_insurer_ids, :all_plans_ids, :procedures, to: :@import

  def initialize(import)
    @import = import
    @professional_units = {}
  end

  def perform
    data['profissional'].group_by { |row| plain(split_prefix(row['nome']).last) }.each_value { |rows| import_professional(rows) }
    import_prices
  end

  private

  def import_professional(rows)
    professional = account.professionals.find_by(legacy_id: rows.pluck('id')) || account.professionals.new(legacy_id: rows.first['id'])
    professional.assign_attributes(professional_attributes(rows))
    professional.specialty_names = specialty_names(rows)
    professional = persist(professional, 'Profissional') or return

    rows.each { |row| import_professional_unit(professional, row) }
  end

  def professional_attributes(rows) # rubocop:disable Metrics/AbcSize
    prefix, name = split_prefix(rows.first['nome'])
    codes = rows.pluck('integration_data').compact_blank.uniq
    report.review!("#{name}: códigos de integração diferentes por unidade (#{codes.join(', ')}); ficou #{codes.first}") if codes.size > 1
    education = merged(rows, 'graduacao')
    first = ->(field) { rows.pluck(field).find(&:present?) }
    min_age = first.call('idade_minima')
    max_age = first.call('idade_maxima')
    {
      prefix: prefix, name: name, integration_code: codes.first, education: education,
      differentials: merged(rows, 'diferencial'), experiences: merged(rows, 'experiencia'),
      symptoms: merged(rows, 'sintomas_atendidos'), conditions: merged(rows, 'doencas_tratadas'),
      when_to_seek: first.call('quando_procurar'), instagram_url: first.call('instagram'),
      private_payment_note: first.call('formas_pagamento_particular'), absence_reason: first.call('motivo_ausencia'),
      absence_note: first.call('observacao_ausencia'), age_note: first.call('observacao_idade'),
      age_scope: min_age || max_age ? 'range' : 'unset', min_age: min_age, max_age: max_age,
      active: rows.any? { |row| row['ativo'] != false }
    }.merge(council(education))
  end

  def merged(rows, field)
    rows.flat_map { |row| list(row[field]) }.uniq
  end

  def specialty_names(rows)
    specialties = data['especialidade'].to_h { |row| [row['id'], row['nome']] }
    ids = rows.pluck('id')
    names = data['profissional_especialidade'].select { |row| ids.include?(row['profissional_id']) }
                                              .filter_map { |row| specialties[row['especialidade_id']] }.uniq(&:downcase)
    if names.size > Professional::MAX_SPECIALTIES
      report.review!("#{rows.first['nome']}: mais de #{Professional::MAX_SPECIALTIES} especialidades; ficaram de fora #{names.drop(5).join(', ')}")
    end
    names.first(Professional::MAX_SPECIALTIES)
  end

  def import_professional_unit(professional, row) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity
    unit = units[row['unidade_id']] or return
    insurer_rows = data['profissional_unidade_convenio'].select { |link| link['profissional_id'] == row['id'] && link['ativo'] != false }
    link = professional.professional_units.find_or_initialize_by(clinic_unit: unit)
    link.insurers_scope = insurer_rows.any? ? 'listed' : 'all'
    link = persist(link, 'Profissional na unidade') or return

    @professional_units[row['id']] = link
    taken = insurer_rows.filter_map { |item| insurers[item['unidade_convenio_id']] }.uniq
    link.replace_insurer_rules!(taken.map { |insurer| { clinic_insurer_id: insurer.id } })
    import_schedules(link, row)
  end

  def import_schedules(link, row)
    link.schedules.destroy_all
    data['profissional_agenda'].select { |item| item['profissional_id'] == row['id'] && item['ativo'] != false }.each do |item|
      schedule = link.schedules.new(weekday: item['dia_semana'], starts_at: item['inicio'], ends_at: item['fim'], note: item['local_observacao'])
      persist(schedule, 'Agenda do profissional')
    end
  end

  def import_prices
    without_professional, rows = data['ppcp'].partition { |row| row['profissional_id'].nil? }
    without_professional = without_professional.size
    lines = rows.filter_map { |row| price_line(row) }
    report.review!("#{without_professional} linhas de preço (PPCP) sem profissional ficaram de fora") if without_professional.positive?

    lines.group_by { |line| line.values_at(:link, :procedure, :insurer) }.each_value do |group|
      collapse_plans(group).each do |line|
        save_price(line)
      end
    end
  end

  # Private ("Particular") has no insurer and "Todos os planos" no plan; anything else must have been imported.
  def price_line(row) # rubocop:disable Metrics/AbcSize
    found = { profissional: @professional_units[row['profissional_id']], procedimento: procedures[row['procedimento_id']] }
    found[:convênio] = insurers[row['convenio_id']] if private_insurer_ids.exclude?(row['convenio_id'])
    found[:plano] = plans[row['plano_id']] if row['plano_id'] && all_plans_ids.exclude?(row['plano_id'])
    missing = found.select { |_, value| value.nil? }.keys
    return report.review!("PPCP #{row['id']}: #{missing.join(', ')} não encontrado") && nil if missing.any?

    { link: found[:profissional], procedure: found[:procedimento], insurer: found[:convênio], plan: found[:plano], row: row,
      price: ppcp_price(row, insurer: found[:convênio]) }
  end

  # The insurer's line plus the plans priced differently; with no insurer line and one price in every
  # plan, a single line without a plan.
  def collapse_plans(group)
    base, by_plan = group.partition { |line| line[:plan].nil? }
    return [by_plan.first.merge(plan: nil)] if base.empty? && by_plan.pluck(:price).uniq.one?
    return by_plan if base.empty?

    [base.first] + by_plan.reject { |line| line[:price] == base.first[:price] }
  end

  def save_price(line)
    price = line[:link].prices.find_or_initialize_by(clinic_procedure: line[:procedure], clinic_insurer: line[:insurer],
                                                     clinic_insurance_plan: line[:plan])
    price.assign_attributes(**line[:price], notes: line[:row]['observacoes'], active: line[:row]['ativo'] != false, legacy_id: line[:row]['id'])
    persist(price, 'Preço (PPCP)')
  end
end
