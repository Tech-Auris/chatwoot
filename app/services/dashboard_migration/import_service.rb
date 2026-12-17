# Copies one clinic from the Dashboard (Supabase) into the Rails cadastro of the account (story
# 17th71z9k5a): AI assistant, tools, units (policies, hours, differentials, private payment),
# insurers and plans, procedure categories and procedures, professionals (one profile per person,
# with specialties, schedule, insurers and prices per unit).
#
# A dry-run (apply: false) runs everything and rolls back, so the report says exactly what would
# change. Running it again does not duplicate: every record keeps the Dashboard id in `legacy_id`
# (or is found by its natural key). Nothing is written to the Dashboard.
#
#   DashboardMigration::ImportService.new(account: account, data: DashboardMigration::Source.from_db(account.id)).perform
class DashboardMigration::ImportService # rubocop:disable Metrics/ClassLength
  include DashboardMigration::Values

  attr_reader :account, :data, :report, :units, :insurers, :plans, :private_insurer_ids, :all_plans_ids, :procedures

  def initialize(account:, data:, apply: false)
    @account = account
    @data = data
    @apply = apply
    @report = DashboardMigration::Report.new
    @units = {}
    @insurers = {}
    @plans = {}
    @private_insurer_ids = Set.new
    @all_plans_ids = Set.new
    @procedures = {}
  end

  def perform
    clinica = data['clinica'].first
    return report.tap { report.error!("Nenhuma clínica do Dashboard com account_id #{account.id}") } if clinica.nil?

    ActiveRecord::Base.transaction do
      import_all(clinica)
      raise ActiveRecord::Rollback unless @apply
    end
    report
  end

  private

  def import_all(clinica)
    import_profile(clinica)
    import_tools
    import_units
    import_business_hours
    import_insurers
    import_procedures
    DashboardMigration::ProfessionalsImport.new(self).perform
  end

  def import_profile(clinica)
    profile = account.account_ai_profile || account.build_account_ai_profile
    profile.assign_attributes(
      assistant_name: clinica['nome_assistente'], assistant_role: clinica['funcao_assistente'],
      objective: clinica['objetivo_assistente'], scope: clinica['escopo'],
      restrictions: clinica['restricoes'].to_s.lines.map(&:strip).compact_blank,
      writing_style: clinica['estilo_escrita'], human_escalation: clinica['escalacao_humana'],
      languages: list(clinica['idiomas']).presence || ['pt-BR']
    )
    persist(profile, 'Assistente IA')
  end

  # The global catalog is created from the Dashboard the first time a tool shows up; after that it is
  # kept in Super Admin, so a later import never overwrites it.
  def import_tools # rubocop:disable Metrics/AbcSize
    tools = data['ferramenta'].to_h do |row|
      tool = AiTool.find_or_initialize_by(key: row['nome'].parameterize(separator: '_'))
      if tool.new_record?
        tool.assign_attributes(name: row['nome'], default_prompt: row['interno_texto_prompt'].presence, absence_phrase: row['frase_ausencia'],
                               active: row['ativo'] != false)
      end
      [row['id'], persist(tool, 'Ferramenta (catálogo)')]
    end

    data['clinica_ferramenta'].each do |row|
      tool = tools[row['ferramenta_id']] or next
      link = account.account_ai_tools.find_or_initialize_by(ai_tool: tool)
      link.assign_attributes(enabled: row['ativo'] != false, prompt_override: row['interno_texto_prompt'].presence)
      persist(link, 'Ferramenta da clínica')
      report.review!("Ferramenta #{tool.name}: observação não migrada (#{row['observacoes']})") if row['observacoes'].present?
    end
  end

  def import_units
    data['unidade'].each do |row|
      unit = persist(account.clinic_units.find_or_initialize_by(legacy_id: row['id']).tap { |record| record.assign_attributes(unit_attributes(row)) },
                     'Unidade')
      next unless unit

      @units[row['id']] = unit
      unit.replace_differentials!(list(row['diferenciais']).first(ClinicUnit::MAX_DIFFERENTIALS).map do |text|
        { category: 'other', text: text.truncate(250) }
      end)
      import_payment_methods(unit, row)
    end
  end

  def unit_attributes(row) # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    facilities = list(row['infraestrutura'])
    known = facilities.index_with { |text| infrastructure_item(text) }
    not_performed = list(row['nao_realiza'])
    rescheduling = list(row['politica_agendamento_reagendamento'])
    cancellation = list(row['politica_agendamento_cancelamento'])
    no_show = list(row['politica_agendamento_noshow'])
    {
      name: row['nome'], email: row['email'], zip_code: zip_code(row['cep']), street: row['rua'], number: row['numero'],
      complement: row['complemento'], neighborhood: row['bairro'], city: row['cidade'], state: row['estado'].to_s.strip.upcase.presence,
      maps_url: row['maps_url'], references: list(row['referencia']), website_url: row['site'], instagram_url: row['site_instagram'],
      phones: phones(row['telefones']), telemedicine: row['telemedicina'] == true, other_scope_items: list(row['escopo']),
      not_performed: not_performed, not_performed_state: policy_state(not_performed),
      infrastructure: known.values.compact.index_with(true),
      other_facilities: known.select { |_, key| key.nil? }.keys.map { |text| { 'name' => text, 'description' => '' } },
      min_booking_notice_minutes: row['politica_agendamento_antecedencia_minutos'], late_tolerance_minutes: row['politica_tolerancia_atraso_minutos'],
      specific_rules: list(row['regras_especifica_clinica']), patient_guidance: list(row['orientacao_paciente']),
      rescheduling_rules: rescheduling, rescheduling_policy_state: policy_state(rescheduling),
      cancellation_rules: cancellation, cancellation_policy_state: policy_state(cancellation),
      no_show_rules: no_show, no_show_policy_state: policy_state(no_show),
      integration_code: row['integration_data'], active: row['ativo'] != false
    }
  end

  def import_payment_methods(unit, row)
    list(row['formas_pagamento_particular']).each do |text|
      method = payment_method(text)
      next report.review!("#{unit.name}: forma de pagamento \"#{text}\" não reconhecida") if method.nil?

      persist(unit.private_payment_methods.find_or_initialize_by(payment_method: method), 'Forma de pagamento')
    end
  end

  # One row per weekday in Rails; the Dashboard may have several intervals a day (they become the
  # opening of the first and the closing of the last, with the intervals in the note).
  def import_business_hours # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity
    data['unidade_horario'].group_by { |row| [row['unidade_id'], row['dia_semana']] }.each do |(unit_id, weekday), rows|
      unit = @units[unit_id] or next
      rows = rows.sort_by { |row| row['abre'] }
      note = [rows.size > 1 ? rows.map { |row| "#{row['abre'].first(5)}–#{row['fecha'].first(5)}" }.join(', ') : nil,
              *rows.pluck('observacao')].compact_blank.join('; ')
      hour = unit.business_hours.find_or_initialize_by(weekday: weekday)
      hour.assign_attributes(active: rows.any? { |row| row['ativo'] != false }, opens_at: rows.first['abre'], closes_at: rows.pluck('fecha').max,
                             note: note.presence)
      persist(hour, 'Horário da unidade')
    end
  end

  def import_insurers
    plans_by_insurer = data['unidade_plano'].group_by { |row| row['unidade_convenio_id'] }
    data['unidade_convenio'].each do |row|
      unit = @units[row['unidade_id']] or next
      next @private_insurer_ids << row['id'] if private_insurer?(row['nome'])

      import_insurer(unit, row, plans_by_insurer.fetch(row['id'], []))
    end
    @units.each_value { |unit| apply_insurance_acceptance(unit) }
  end

  def import_insurer(unit, row, plan_rows) # rubocop:disable Metrics/AbcSize
    every_plan = plan_rows.empty? || plan_rows.any? { |plan| all_plans?(plan['nome']) }
    insurer = unit.insurers.find_or_initialize_by(legacy_id: row['id'])
    insurer.assign_attributes(name: row['nome'], ans_code: row['codigo_ans'], integration_code: row['integration_data'], notes: row['observacoes'],
                              plans_scope: every_plan ? 'all' : 'listed', active: row['ativo'] != false)
    insurer = persist(insurer, 'Convênio') or return
    @insurers[row['id']] = insurer
    report.review!("#{unit.name} › #{insurer.name}: observação (#{row['observacoes'].squish})") if row['observacoes'].present?
    plan_rows.each { |plan_row| import_plan(insurer, plan_row) }
  end

  def import_plan(insurer, row)
    return @all_plans_ids << row['id'] if all_plans?(row['nome'])

    plan = insurer.plans.find_or_initialize_by(legacy_id: row['id'])
    plan.assign_attributes(name: row['nome'], code: row['codigo'], kind: row['tipo'], integration_code: row['integration_data'],
                           notes: row['observacoes'], active: row['ativo'] != false)
    @plans[row['id']] = persist(plan, 'Plano')
    report.review!("#{insurer.name} › #{plan.name}: observação (#{row['observacoes'].squish})") if row['observacoes'].present?
  end

  # Insurers registered => listed; only "Particular" => private only; nothing => not answered.
  def apply_insurance_acceptance(unit)
    private_only = data['unidade_convenio'].any? { |row| row['unidade_id'] == unit.legacy_id && @private_insurer_ids.include?(row['id']) }
    unit.insurance_acceptance = if unit.insurers.any? then 'listed'
                                elsif private_only then 'none'
                                else
                                  unit.insurance_acceptance
                                end
    unit.save! if unit.changed?
  end

  def import_procedures # rubocop:disable Metrics/AbcSize
    categories = import_categories
    data['procedimento'].each do |row|
      unit = @units[row['unidade_id']] or next
      procedure = unit.procedures.find_or_initialize_by(legacy_id: row['id'])
      tuss = row['codigo_tuss'].to_s.gsub(/\D/, '')
      procedure.assign_attributes(
        name: row['nome'], integration_code: row['integration_data'], tuss_code: tuss.presence || row['codigo_tuss'].presence,
        duration_minutes: row['duracao_em_minutos'], description: row['descricao'], notes: row['observacoes'],
        requires_specific_professional: row['requer_profissional_especifico'] == true, ai_bookable: row['agendavel'] != false,
        active: row['ativo'] != false, category: categories[row['procedimento_categoria_id']], **procedure_price(row)
      )
      @procedures[row['id']] = persist(procedure, 'Procedimento')
    end
  end

  def import_categories # rubocop:disable Metrics/AbcSize
    kinds = ProcedureCategoryKind.all.index_by { |kind| plain(kind.name) }
    global = data['categoria'].to_h { |row| [row['id'], row['nome']] }
    data['procedimento_categoria'].to_h do |row|
      unit = @units[row['unidade_id']] or next [row['id'], nil]
      kind = kinds[plain(global[row['categoria_id']])] || kinds[plain(row['nome'])] || ProcedureCategoryKind.find_by!(key: 'custom')
      category = unit.procedure_categories.find_or_initialize_by(legacy_id: row['id'])
      category.assign_attributes(kind: kind, name: plain(row['nome']) == plain(kind.name) ? nil : row['nome'], description: row['descricao'],
                                 requires_specific_professional: row['requer_profissional_especifico'] == true, active: row['ativo'] != false)
      [row['id'], persist(category, 'Categoria de procedimento')]
    end
  end

  public

  # Saves the record and counts it. A value that does not fit a Rails rule is dropped (lists are cut
  # to their limit) and reported; a record that still does not fit is skipped and reported.
  # Returns the record, or nil when skipped.
  def persist(record, kind) # rubocop:disable Metrics/AbcSize, Metrics/CyclomaticComplexity, Metrics/PerceivedComplexity
    result = if record.new_record? then 'criados'
             elsif record.changed? then 'atualizados'
             else
               'sem mudança'
             end
    return record.tap { report.count(kind, result) } if result == 'sem mudança'

    report.change!("#{kind} \"#{label(record)}\": #{record.changed.join(', ')}") if result == 'atualizados'
    return record.tap { report.count(kind, result) } if record.save || (drop_invalid_values(record, kind) && record.save)

    report.review!("#{kind} \"#{label(record)}\" não importado: #{record.errors.full_messages.to_sentence}")
    report.count(kind, 'ignorados')
    nil
  end

  private

  def drop_invalid_values(record, kind) # rubocop:disable Metrics/CyclomaticComplexity
    fields = record.errors.attribute_names.map(&:to_s)
    return false unless fields.all? { |field| droppable?(record, field) }

    fields.each do |field|
      value = record.public_send(field)
      limit = record.class.const_defined?(:LIST_LIMITS) && record.class::LIST_LIMITS[field.to_sym]
      record.public_send("#{field}=", value.is_a?(Array) && limit ? value.first(limit) : record.class.column_defaults[field])
      report.review!("#{kind} \"#{label(record)}\": #{field} fora da regra (#{Array(value).join(' | ').truncate(120)})")
    end
    true
  end

  def droppable?(record, field)
    record.class.column_names.include?(field) && !field.end_with?('_id') && field != 'price_state'
  end

  def label(record)
    record.try(:name).presence || record.try(:assistant_name).presence || record.class.name
  end
end
