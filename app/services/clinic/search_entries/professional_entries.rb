# One entry per professional × active unit: profile, schedule in the unit, the insurers they take
# there with the exceptions (R9) and the procedures they perform. A professional without a unit has
# one entry without a unit; a deactivated one only says they no longer serve.
class Clinic::SearchEntries::ProfessionalEntries
  include Clinic::SearchText

  attr_reader :professional, :links

  def initialize(professional, links)
    @professional = professional
    @links = links.select { |link| link.clinic_unit.active? }
  end

  def entries
    return [entry(nil, "#{person(professional)} não atende mais na clínica.")] unless professional.active?
    return [entry(nil, join_lines(person(professional), profile))] if links.empty?

    links.map { |link| entry(link, join_lines("#{person(professional)}, na unidade #{link.clinic_unit.name}", profile, unit_lines(link))) }
  end

  private

  def entry(link, texto)
    { entity_type: 'profissional', entity_id: professional.id, clinic_unit_id: link&.clinic_unit_id, titulo: person(professional), texto: texto,
      refs: { professional_id: professional.id, clinic_unit_id: link&.clinic_unit_id, integration_code: professional.integration_code,
              legacy_id: professional.legacy_id }.compact }
  end

  def profile # rubocop:disable Metrics/AbcSize
    [field('Especialidades', professional.specialties.map(&:name).sort), field('Registro', registry), field('Faixa etária', age),
     bullets('Formação', professional.education), bullets('Experiência', professional.experiences),
     bullets('Diferenciais', professional.differentials), field('Sintomas que trata', professional.symptoms),
     field('Condições que trata', professional.conditions), field('Quando procurar', professional.when_to_seek),
     field('Particular', professional.private_payment_note), field('Instagram', professional.instagram_url), field('Ausência', absence)]
  end

  def unit_lines(link)
    unit = link.clinic_unit
    [bullets("Horários na unidade #{unit.name}", schedule(link)), insurers(link), field('Procedimentos', procedures(link))]
  end

  def registry
    council = [professional.council, professional.council_number].compact_blank.join(' ')
    council = [council, professional.council_uf].compact_blank.join('/') if council.present?
    [council, ("RQE #{professional.rqe}" if professional.rqe.present?)].compact_blank.join(', ')
  end

  def age
    text = case professional.age_scope
           when 'all' then 'atende todas as idades'
           when 'range' then age_range
           end
    return if text.nil?

    professional.age_note.present? ? "#{text} (#{professional.age_note})" : text
  end

  def age_range
    min_age = professional.min_age
    max_age = professional.max_age
    return "atende de #{min_age} a #{max_age} anos" if min_age && max_age

    min_age ? "atende a partir de #{min_age} anos" : "atende até #{max_age} anos"
  end

  def absence
    [professional.absence_reason, professional.absence_note].compact_blank.join(' - ')
  end

  def schedule(link)
    week(link.schedules.group_by(&:weekday).transform_values do |items|
      items.map { |item| [hour(item.starts_at), 'às', hour(item.ends_at), ("(#{item.note})" if item.note.present?)].compact.join(' ') }
    end)
  end

  def insurers(link)
    unit = link.clinic_unit
    return if unit.insurance_acceptance == 'unset'
    return "Convênios na unidade #{unit.name}: não atende convênios, só particular." if unit.insurance_acceptance == 'none'

    active = unit.insurers.select(&:active?)
    taken = active.select { |insurer| link.accepts?(insurer) }.map { |insurer| with_plans(insurer) }
    [bullets("Convênios que atende na unidade #{unit.name}", taken), field('Não atende os convênios', excluded_insurers(link, active))]
  end

  def excluded_insurers(link, active)
    link.insurer_rules.select(&:excluded?).filter_map do |rule|
      insurer = active.find { |item| item.id == rule.clinic_insurer_id }
      "#{insurer.name} (#{rule.exclusion_reason})" if insurer
    end.sort
  end

  def procedures(link)
    ids = link.prices.select(&:active?).map(&:clinic_procedure_id).uniq
    link.clinic_unit.procedures.select { |procedure| procedure.active? && ids.include?(procedure.id) }.map(&:name)
  end
end
