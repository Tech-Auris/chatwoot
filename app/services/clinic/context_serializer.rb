# The clinic context the secretary AI reads (GET /api/v1/accounts/:id/clinic_context), built from the
# Rails cadastro of a migrated account. It keeps the keys and field names of the n8n cache of the
# Dashboard (`clinica`, `unidade`, `ppcp`…), so the prompt builder changes little, with the
# 07/12 and 16/12 adjustments of the AI-context contract:
#
# - only active records; inactive professionals, units, insurers, plans and procedures never appear;
# - no nulls and no blank values: a missing field is left out, never sent as "" or null;
# - fields with a state arrive as the state (`age_scope` all|range|unset; policies rules|none|unset;
#   price amount|on_request|free|covered|copay|not_covered, plus unset on the procedure base price);
#   `unset` means "não informado", never "todas as idades" or "nenhuma";
# - weekdays come ordered Sunday → Saturday, as the number (compatibility) and the pt-BR name;
#   each unit also brings `horario_resumo` ("segunda a sexta, 8h às 18h; sábado, 8h às 12h");
# - `convenio` and `plano` (dead keys) are gone; `integration_data` is kept for the Agenda agent.
#
# `id`/`*_id` are join keys between the arrays, for the builder only (never written in the text).
# A `profissional` row is one professional in one unit (the Dashboard shape): its id is the
# professional-unit link, referenced by `profissional_agenda`, `profissional_especialidade` and `ppcp`.
class Clinic::ContextSerializer
  include Clinic::ContextText

  def initialize(account)
    @account = account
  end

  def as_json(*)
    {
      clinica: [clinica], unidade: units.map { |unit| unidade(unit) }, unidade_horario: unidade_horario,
      unidade_convenio: insurers.map { |insurer| unidade_convenio(insurer) }, unidade_plano: unidade_plano,
      profissional: links.map { |link| profissional(link) }, profissional_agenda: profissional_agenda,
      procedimento: procedures.map { |procedure| procedimento(procedure) }, ppcp: ppcp,
      especialidade: specialties.map { |specialty| clean(id: specialty.id, nome: specialty.name) },
      profissional_especialidade: profissional_especialidade, ferramenta: ferramenta, clinica_ferramenta: clinica_ferramenta
    }
  end

  private

  attr_reader :account

  def clinica
    profile = account.account_ai_profile
    clean(
      nome: account.name, nome_assistente: profile&.assistant_name, funcao_assistente: profile&.assistant_role,
      objetivo_assistente: profile&.objective, escopo: profile&.scope, restricoes: profile&.restrictions,
      estilo_escrita: profile&.writing_style, escalacao_humana: profile&.human_escalation, idiomas: profile&.languages
    )
  end

  def unidade(unit) # rubocop:disable Metrics/AbcSize
    clean(
      id: unit.id, nome: unit.name, email: unit.email, cep: unit.zip_code, rua: unit.street, numero: unit.number,
      complemento: unit.complement, bairro: unit.neighborhood, cidade: unit.city, estado: unit.state, maps_url: unit.maps_url,
      referencia: unit.references, site: unit.website_url, site_instagram: unit.instagram_url, telefones: phones(unit),
      horario_resumo: hours_summary(open_hours(unit)), escopo: (unit.scope_categories + unit.other_scope_items).uniq,
      nao_realiza_estado: unit.not_performed_state, nao_realiza: unit.not_performed,
      infraestrutura: infrastructure(unit), diferenciais: unit.differentials.map(&:text),
      formas_pagamento_particular: payment_methods(unit), aceita_convenios: unit.insurance_acceptance,
      politica_chegada_antecedencia_minutos: unit.arrival_advance_minutes,
      politica_agendamento_antecedencia_minutos: unit.min_booking_notice_minutes,
      politica_tolerancia_atraso_minutos: unit.late_tolerance_minutes,
      dados_obrigatorios: booking_fields(unit), politica_agendamento_critico: unit.critical_rules,
      regras_especifica_clinica: unit.specific_rules, orientacao_paciente: unit.patient_guidance,
      politica_agendamento_reagendamento_estado: unit.rescheduling_policy_state, politica_agendamento_reagendamento: unit.rescheduling_rules,
      politica_agendamento_cancelamento_estado: unit.cancellation_policy_state, politica_agendamento_cancelamento: unit.cancellation_rules,
      politica_agendamento_noshow_estado: unit.no_show_policy_state, politica_agendamento_noshow: unit.no_show_rules,
      integration_data: unit.integration_code
    )
  end

  def unidade_horario
    units.flat_map do |unit|
      open_hours(unit).map do |hour|
        clean(unidade_id: unit.id, dia_semana: hour.weekday, dia_semana_nome: weekday_name(hour.weekday),
              abre: clock(hour.opens_at), fecha: clock(hour.closes_at), observacao: hour.note)
      end
    end
  end

  def unidade_convenio(insurer)
    clean(id: insurer.id, unidade_id: insurer.clinic_unit_id, nome: insurer.name, codigo_ans: insurer.ans_code,
          planos: insurer.plans_scope, observacoes: insurer.notes, integration_data: insurer.integration_code)
  end

  def unidade_plano
    insurers.flat_map do |insurer|
      insurer.plans.select(&:active?).map do |plan|
        clean(id: plan.id, unidade_convenio_id: insurer.id, nome: plan.name, codigo: plan.code, tipo: plan.kind, observacoes: plan.notes,
              excluido: plan.excluded? || nil, motivo_exclusao: plan.exclusion_reason, integration_data: plan.integration_code)
      end
    end
  end

  def profissional(link)
    professional = link.professional
    clean(
      id: link.id, unidade_id: link.clinic_unit_id, nome: [prefix(professional), professional.name].compact.join(' '),
      conselho: council(professional), rqe: professional.rqe, faixa_etaria: professional.age_scope,
      idade_minima: professional.min_age, idade_maxima: professional.max_age, observacao_idade: professional.age_note,
      graduacao: professional.education, diferencial: professional.differentials, experiencia: professional.experiences,
      sintomas_atendidos: professional.symptoms, doencas_tratadas: professional.conditions, quando_procurar: professional.when_to_seek,
      instagram: professional.instagram_url, formas_pagamento_particular: professional.private_payment_note,
      motivo_ausencia: professional.absence_reason, observacao_ausencia: professional.absence_note,
      integration_data: professional.integration_code
    )
  end

  def profissional_agenda
    links.flat_map do |link|
      link.schedules.sort_by { |schedule| [schedule.weekday, schedule.starts_at] }.map do |schedule|
        clean(profissional_id: link.id, dia_semana: schedule.weekday, dia_semana_nome: weekday_name(schedule.weekday),
              inicio: clock(schedule.starts_at), fim: clock(schedule.ends_at), local_observacao: schedule.note)
      end
    end
  end

  def profissional_especialidade
    links.flat_map do |link|
      link.professional.specialties.map { |specialty| { profissional_id: link.id, especialidade_id: specialty.id } }
    end
  end

  def procedimento(procedure)
    category = procedure.category if procedure.category&.active?
    clean(
      id: procedure.id, unidade_id: procedure.clinic_unit_id, nome: procedure.name, categoria: category&.display_name,
      descricao: procedure.description, observacoes: procedure.notes, orientacao_paciente: procedure.patient_guidance,
      duracao_em_minutos: procedure.duration_minutes, codigo_tuss: procedure.tuss_code, preco: procedure.price_state,
      valor: reais(procedure.base_price_cents), observacao_preco: procedure.price_note,
      requer_profissional_especifico: procedure.requires_specific_professional? || category&.requires_specific_professional? || nil,
      agendavel: procedure.ai_bookable?, integration_data: procedure.integration_code
    )
  end

  def ppcp
    links.flat_map { |link| link.prices.select { |price| price_shown?(price) }.map { |price| ppcp_row(link, price) } }
  end

  # Active, and every record it points at is in the context (nil = private price, or no plan).
  def price_shown?(price)
    price.active? && shown_ids[:procedures].include?(price.clinic_procedure_id) && shown_ids[:insurers].include?(price.clinic_insurer_id) &&
      shown_ids[:plans].include?(price.clinic_insurance_plan_id)
  end

  def shown_ids
    @shown_ids ||= { procedures: procedures.to_set(&:id), insurers: insurers.to_set(&:id) << nil,
                     plans: insurers.flat_map { |insurer| insurer.plans.select(&:active?).map(&:id) }.to_set << nil }
  end

  def ppcp_row(link, price)
    clean(profissional_id: link.id, unidade_id: link.clinic_unit_id, procedimento_id: price.clinic_procedure_id,
          convenio_id: price.clinic_insurer_id, plano_id: price.clinic_insurance_plan_id, preco: price.price_state,
          valor_procedimento: reais(price.amount_cents), observacoes: price.notes)
  end

  # Every active tool of the catalog (its absence phrase is what the AI says when the clinic lacks it).
  def ferramenta
    AiTool.active.order(:name).map do |tool|
      clean(id: tool.id, nome: tool.name, interno_texto_prompt: tool.default_prompt, frase_ausencia: tool.absence_phrase)
    end
  end

  def clinica_ferramenta
    account.account_ai_tools.where(enabled: true).joins(:ai_tool).merge(AiTool.active).includes(:ai_tool).map do |link|
      clean(ferramenta_id: link.ai_tool_id, interno_texto_prompt: link.prompt)
    end
  end

  def units
    @units ||= account.clinic_units.active.includes(:differentials, :business_hours, :private_payment_methods).order(:name).to_a
  end

  def insurers
    @insurers ||= ClinicInsurer.active.where(clinic_unit_id: units.map(&:id)).includes(:plans).order(:clinic_unit_id, :name).to_a
  end

  def procedures
    @procedures ||= ClinicProcedure.active.where(clinic_unit_id: units.map(&:id)).includes(:category).order(:clinic_unit_id, :name).to_a
  end

  def links
    @links ||= ProfessionalUnit.joins(:professional).merge(account.professionals.active).where(clinic_unit_id: units.map(&:id))
                               .includes(:schedules, :prices, professional: :specialties).order('professionals.name', :clinic_unit_id).to_a
  end

  def specialties
    links.flat_map { |link| link.professional.specialties }.uniq.sort_by(&:name)
  end

  def open_hours(unit)
    unit.business_hours.select(&:active?).sort_by(&:weekday)
  end

  def phones(unit)
    unit.phones.filter_map do |phone|
      clean(setor: phone['sector'], numero: phone['number'], responsavel: phone['responsible']) if phone['number'].present?
    end
  end

  def infrastructure(unit)
    known = unit.infrastructure.select { |_, value| value }.keys.map { |key| t("infrastructure.#{key}") }
    others = unit.other_facilities.map { |item| [item['name'], item['description'].presence].compact.join(': ') }
    (known + others).compact_blank
  end

  def payment_methods(unit)
    unit.private_payment_methods.select(&:active?).sort_by { |method| ClinicPrivatePaymentMethod::PAYMENT_METHODS.index(method.payment_method) }
        .map { |method| [t("payment_methods.#{method.payment_method}"), method.notes.presence].compact.join(': ') }
  end

  def booking_fields(unit)
    unit.required_booking_fields.map { |field| t("booking_fields.#{field}") } + unit.custom_booking_fields
  end

  def council(professional)
    [professional.council, professional.council_number, professional.council_uf].compact_blank.join(' ').presence
  end

  def prefix(professional)
    professional.prefix.present? ? t("prefixes.#{professional.prefix}") : nil
  end

  def reais(cents)
    cents && (cents / 100.0)
  end

  # Drops nil and blank values (never false): the AI must not read a null or an empty label.
  def clean(hash)
    hash.reject { |_, value| value.nil? || (value.respond_to?(:empty?) && value.empty?) }
  end
end
