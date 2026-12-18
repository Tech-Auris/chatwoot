# Books (or edits, or reschedules) an appointment in the native Agenda (Padrão plan). In one
# transaction, holding the professional's row (`SELECT … FOR UPDATE`) so two bookings of the same
# professional never pass at once:
#   - the patient comes from `conversation_display_id`, `contact_id` or `patient_id` (a patient
#     without a contact gets one, by phone or e-mail when the account has it);
#   - the end is the start plus the procedures' durations (`duration_minutes`, else 30 each);
#   - each procedure's expected price comes from Pricing::ResolveService for its payer;
#   - a time taken by another open appointment, blocked or outside the professional's schedule is
#     refused, unless it is booked as a walk-in (`walk_in`, "encaixe");
#   - the text fields read by the n8n reminders and the reports are filled from the records.
# Booking and rescheduling move the linked conversation in the funnel (Agenda::FunnelSync).
#
# Booked by the AI (`ai`: the account's AI user, or `created_via` "ai") it is never a walk-in, it
# follows Agenda::AiBookingRules too and its conflicts answer 409 with up to 5 free alternatives.
# `contact_id` or `patient_id` win over the conversation's contact: booking for someone else.
class Agenda::BookingService
  class Refused < StandardError
    attr_reader :code, :status, :details

    # `details` go into the answer next to the code: the alternatives of a conflict, or the
    # patient's appointment that is already booked.
    def initialize(code, status: :unprocessable_entity, details: {})
      @code = code
      @status = status
      @details = details
      super(I18n.t("agenda.errors.#{code}"))
    end
  end

  PROCEDURE_DURATION = 30
  CREATED_VIA = %w[ai reception professional].freeze
  CLOSED_STATUSES = %w[attended no_show canceled].freeze
  PROCEDURE_KEYS = %w[clinic_procedure_id clinic_insurer_id clinic_insurance_plan_id clinic_private_payment_method_id payer].freeze

  pattr_initialize [:account!, :params!, { appointment: nil, user: nil, reschedule: false, ai: false }]

  def perform
    raise Refused, :appointment_closed if reschedule && appointment&.status.in?(CLOSED_STATUSES)

    @appointment = appointment || account.appointments.new(status: :scheduled, created_via: created_via)
    Appointment.transaction { book! }
    @appointment
  end

  private

  def book!
    assign_place
    Professional.lock.find(@appointment.professional_id) if @appointment.professional_id
    assign_patient
    assign_details
    assign_times
    ai_rules.check! if ai?
    check_availability!
    @appointment.status = :rescheduled if reschedule
    move = @appointment.new_record? || reschedule
    save_appointment!
    replace_procedures if procedure_items
    Agenda::FunnelSync.move(@appointment, user: user) if move
  end

  def ai_rules
    @ai_rules ||= Agenda::AiBookingRules.new(appointment: @appointment, zone: unit_zone, items: procedure_items,
                                             allow_duplicate: ActiveModel::Type::Boolean.new.cast(attributes[:allow_duplicate]))
  end

  def attributes
    @attributes ||= params.to_h.with_indifferent_access
  end

  def ai?
    ai || attributes[:created_via] == 'ai'
  end

  def created_via
    return 'ai' if ai?

    CREATED_VIA.include?(attributes[:created_via]) ? attributes[:created_via] : 'reception'
  end

  def assign_place
    @appointment.professional = account.professionals.find(attributes[:professional_id]) if attributes.key?(:professional_id)
    @appointment.clinic_unit = account.clinic_units.find(attributes[:clinic_unit_id]) if attributes.key?(:clinic_unit_id)
    raise Refused, :professional_required unless @appointment.professional && @appointment.clinic_unit
    raise Refused, :professional_not_in_unit unless professional_unit

    fill_professional_text
  end

  def fill_professional_text
    @appointment.professional_external_id = @appointment.professional_id.to_s
    @appointment.professional_name = @appointment.professional.name
  end

  def professional_unit
    @professional_unit ||= ProfessionalUnit.includes(:schedules, clinic_unit: :business_hours)
                                           .find_by(professional: @appointment.professional, clinic_unit: @appointment.clinic_unit)
  end

  def assign_patient
    if attributes[:conversation_display_id].present?
      @appointment.conversation = account.conversations.find_by!(display_id: attributes[:conversation_display_id])
      @appointment.contact = @appointment.conversation.contact
    end
    contact = given_contact
    @appointment.contact = contact if contact
    raise Refused, :patient_required unless @appointment.contact
  end

  def given_contact
    return contact_of(account.patients.find(attributes[:patient_id])) if attributes[:patient_id].present?
    return account.contacts.find(attributes[:contact_id]) if attributes[:contact_id].present?
  end

  def contact_of(patient)
    return patient.contact if patient.contact

    contact = (patient.phone_number.present? && account.contacts.find_by(phone_number: patient.phone_number)) ||
              (patient.email.present? && account.contacts.from_email(patient.email)) ||
              account.contacts.create!(name: patient.full_name, phone_number: patient.phone_number.presence, email: patient.email.presence)
    patient.update!(contact: contact) unless Patient.exists?(contact_id: contact.id)
    contact
  end

  def assign_details
    @appointment.walk_in = ActiveModel::Type::Boolean.new.cast(attributes[:walk_in]) if attributes.key?(:walk_in) && !ai?
    @appointment.return_visit = ActiveModel::Type::Boolean.new.cast(attributes[:return_visit]) if attributes.key?(:return_visit)
    @appointment.notes = attributes[:notes] if attributes.key?(:notes)
  end

  def assign_times
    length = @appointment.ends_at && @appointment.scheduled_for && (@appointment.ends_at - @appointment.scheduled_for)
    @appointment.scheduled_for = Agenda::TimeParam.parse!(attributes[:starts_at], 'starts_at') if attributes.key?(:starts_at)
    raise Refused, :starts_at_required unless @appointment.scheduled_for

    @appointment.ends_at = @appointment.scheduled_for + duration(length)
  end

  def duration(current_length)
    return procedure_items.sum { |item| item[:procedure].duration_minutes || PROCEDURE_DURATION }.minutes if procedure_items.present?
    return attributes[:duration_minutes].to_i.minutes if attributes[:duration_minutes].to_i.positive?

    current_length || PROCEDURE_DURATION.minutes
  end

  def check_availability!
    return if @appointment.walk_in?
    return unless @appointment.new_record? || @appointment.changed.intersect?(%w[scheduled_for ends_at professional_id clinic_unit_id])

    problem = Agenda::Availability.new(professional_unit).problem(@appointment.scheduled_for, @appointment.ends_at, except_id: @appointment.id)
    return unless problem
    raise Refused, problem unless ai?

    raise Refused.new(problem, status: :conflict, details: { alternatives: ai_rules.alternatives })
  end

  # A write that skipped the professional's lock still can't overlap: the exclusion constraint
  # (appointments_no_professional_overlap) answers it as a conflict.
  def save_appointment!
    @appointment.save!
  rescue ActiveRecord::StatementInvalid => e
    raise unless e.cause.is_a?(PG::ExclusionViolation)

    raise Refused.new(:conflict, status: ai? ? :conflict : :unprocessable_entity, details: ai? ? { alternatives: [] } : {})
  end

  def unit_zone
    Agenda::Availability.new(professional_unit).zone
  end

  # The procedures sent, resolved against the unit's records and priced; nil when the list wasn't
  # sent. A single procedure may come flat (`clinic_procedure_id`, `clinic_insurer_id`, …).
  def procedure_items
    return @procedure_items if defined?(@procedure_items)

    @procedure_items = given_procedures&.map { |item| procedure_item(item.to_h.with_indifferent_access) }
  end

  def given_procedures
    return Array(attributes[:procedures]) if attributes.key?(:procedures)

    [attributes.slice(*PROCEDURE_KEYS)] if attributes[:clinic_procedure_id].present?
  end

  def procedure_item(item)
    unit = @appointment.clinic_unit
    insurer = find_given(unit.insurers, item[:clinic_insurer_id])
    procedure = unit.procedures.find(item[:clinic_procedure_id])
    plan = insurer && find_given(insurer.plans, item[:clinic_insurance_plan_id])
    {
      procedure: procedure, payer_kind: insurer ? 'insurance' : 'particular', payer: item[:payer] || attributes[:payer],
      insurer: insurer, plan: plan,
      payment_method: find_given(unit.private_payment_methods, item[:clinic_private_payment_method_id]),
      price: Pricing::ResolveService.new(professional_unit: professional_unit, procedure: procedure, insurer: insurer, plan: plan).perform
    }
  end

  def find_given(scope, id)
    scope.find(id) if id.present?
  end

  def replace_procedures
    @appointment.procedures.delete_all
    rows = procedure_items.map { |item| @appointment.procedures.create!(procedure_row(item)) }
    amounts = rows.filter_map(&:amount_cents)
    @appointment.update!(
      procedure_external_id: rows.first&.clinic_procedure_id&.to_s,
      procedure_name: rows.map(&:procedure_name).join(', ').presence,
      expected_amount_cents: amounts.presence&.sum
    )
  end

  def procedure_row(item)
    price = item[:price]
    {
      account: account, clinic_procedure: item[:procedure], procedure_external_id: item[:procedure].id.to_s,
      procedure_name: item[:procedure].name, payer_kind: item[:payer_kind], clinic_insurer: item[:insurer],
      clinic_insurance_plan: item[:plan], clinic_private_payment_method: item[:payment_method], amount_cents: price[:amount_cents]
    }
  end
end
