# The clinic's registry in one answer, for the Agenda Agent's prompt (GET /agenda/catalog): the
# units (time zone, notice, booking fields, business hours), the professionals (specialties, age
# range, per unit: schedule and insurers taken or excluded), the procedures (duration, whether the
# AI books them, guidance, price and who performs them, ClinicProcedure#performer_link_ids) and the
# insurers with their plans. Ids are the AurisChat ones the other Agenda endpoints take.
# Only active records unless `include_inactive`; `clinic_unit_id` keeps one unit; `q` keeps the
# professionals, procedures and insurers (or plans) whose name has it, accents and case ignored.
class Agenda::CatalogService
  pattr_initialize [:account!, { clinic_unit_id: nil, q: nil, include_inactive: false }]

  def perform
    {
      timezone: account.local_time_zone,
      units: units.map { |unit| unit_json(unit) },
      professionals: professionals.map { |professional| professional_json(professional) },
      procedures: procedures.map { |procedure| procedure_json(procedure) },
      insurers: insurers.map { |insurer| insurer_json(insurer) }
    }
  end

  private

  def active(scope)
    include_inactive ? scope : scope.active
  end

  def units
    @units ||= begin
      scope = active(account.clinic_units).includes(:business_hours).order(:name)
      scope = scope.where(id: clinic_unit_id) if clinic_unit_id.present?
      scope.to_a
    end
  end

  def unit_ids
    units.map(&:id)
  end

  def links
    @links ||= ProfessionalUnit.where(clinic_unit_id: unit_ids).includes(:schedules, :insurer_rules).group_by(&:professional_id)
  end

  def professionals
    active(account.professionals).where(id: links.keys).includes(:specialties).order(:name).select { |professional| matches?(professional.name) }
  end

  def procedures
    active(ClinicProcedure.where(clinic_unit_id: unit_ids)).order(:name).select { |procedure| matches?(procedure.name) }
  end

  def insurers
    active(ClinicInsurer.where(clinic_unit_id: unit_ids)).includes(:plans).order(:name)
                                                         .select { |insurer| matches?(insurer.name, *insurer.plans.map(&:name)) }
  end

  def matches?(*names)
    return true if q.blank?

    term = normalize(q)
    names.any? { |name| normalize(name).include?(term) }
  end

  def normalize(text)
    I18n.transliterate(text.to_s).downcase.strip
  end

  def unit_json(unit)
    {
      id: unit.id, name: unit.name, timezone: unit.timezone, min_booking_notice_minutes: unit.min_booking_notice_minutes,
      required_booking_fields: unit.required_booking_fields, insurance_acceptance: unit.insurance_acceptance,
      business_hours: unit.business_hours.map do |hour|
        { weekday: hour.weekday, opens_at: hour.opens_at&.strftime('%H:%M'), closes_at: hour.closes_at&.strftime('%H:%M'), active: hour.active }
      end
    }
  end

  def professional_json(professional)
    {
      id: professional.id, name: professional.name, specialties: professional.specialties.map(&:name),
      age_scope: professional.age_scope, min_age: professional.min_age, max_age: professional.max_age,
      units: links[professional.id].map { |link| link_json(link) }
    }
  end

  def link_json(link)
    rules = link.insurer_rules
    {
      clinic_unit_id: link.clinic_unit_id, insurers_scope: link.insurers_scope,
      insurer_ids: rules.reject(&:excluded?).map(&:clinic_insurer_id),
      excluded_insurers: rules.select(&:excluded?).map { |rule| { id: rule.clinic_insurer_id, reason: rule.exclusion_reason } },
      schedules: link.schedules.map do |schedule|
        { weekday: schedule.weekday, starts_at: schedule.starts_at.strftime('%H:%M'), ends_at: schedule.ends_at.strftime('%H:%M') }
      end
    }
  end

  def procedure_json(procedure)
    {
      id: procedure.id, clinic_unit_id: procedure.clinic_unit_id, name: procedure.name, duration_minutes: procedure.duration_minutes,
      ai_bookable: procedure.ai_bookable, requires_specific_professional: procedure.requires_specific_professional,
      patient_guidance: procedure.patient_guidance, price_state: procedure.price_state,
      base_price: procedure.base_price_cents && (procedure.base_price_cents / 100.0), professional_ids: performer_ids(procedure)
    }
  end

  # Who performs it (ClinicProcedure#performer_link_ids), as professional ids.
  def performer_ids(procedure)
    unit_links = links.values.flatten.select { |link| link.clinic_unit_id == procedure.clinic_unit_id }
    performing = price_links[procedure.id]
    unit_links.select { |link| performing.nil? || performing.include?(link.id) }.map(&:professional_id).uniq
  end

  def price_links
    @price_links ||= ProfessionalPrice.active.joins(:clinic_procedure).where(clinic_procedures: { clinic_unit_id: unit_ids })
                                      .distinct.pluck(:clinic_procedure_id, :professional_unit_id)
                                      .group_by(&:first).transform_values { |rows| rows.map(&:last) }
  end

  def insurer_json(insurer)
    {
      id: insurer.id, clinic_unit_id: insurer.clinic_unit_id, name: insurer.name, plans_scope: insurer.plans_scope,
      plans: insurer.plans.select { |plan| include_inactive || plan.active? }.map do |plan|
        { id: plan.id, name: plan.name, excluded: plan.excluded, exclusion_reason: plan.exclusion_reason }
      end
    }
  end
end
