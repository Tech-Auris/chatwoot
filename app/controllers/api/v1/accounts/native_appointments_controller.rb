# The native Agenda's appointments (Prontuário Auris, Padrão plan), for the Agenda screen and for
# n8n with a user token. Times go in and out as ISO 8601 with the offset; one without is refused.
#   GET  /appointments?from&to[&professional_id&clinic_unit_id]  every appointment of the period
#   GET  /appointments?contact_id|conversation_display_id|patient_id[&status=open]
#                                                                 the patient's appointments (from
#                                                                 today to +120 days by default)
#   POST /appointments, PATCH /appointments/:id                   book / edit (Agenda::BookingService)
#   POST /appointments/:id/reschedule                             new time, status "rescheduled"
#   POST /appointments/:id/(confirm|arrive|attend|no_show|cancel) Agenda::StatusChangeService
# `from`/`to` take an ISO time or a date (yyyy-mm-dd, both included, in the unit's or the account's
# time zone). Booking and rescheduling take the `Idempotency-Key` header (NativeAgenda). The
# account's AI user always books as the AI (`created_via` "ai", with its rules and 409s).
# Only the native Agenda's own appointments (Appointment.native) are listed or found here: one mirrored
# from an ERP (also from the one a migrated clinic used before) or reported by the n8n funnel sync is
# a 404. Writing needs the Padrão plan (NativeAppointmentPolicy); the sync endpoints (funnel move, conversations/:id/appointments) are
# the ones n8n keeps using on the Free plan.
class Api::V1::Accounts::NativeAppointmentsController < Api::V1::Accounts::BaseController
  include NativeAgenda

  MAX_DAYS = 31
  PATIENT_DAYS = 120
  STATUS_ACTIONS = %w[confirm arrive attend no_show cancel].freeze
  PATIENT_FILTERS = %i[contact_id conversation_display_id patient_id].freeze
  PERMITTED = [:contact_id, :conversation_display_id, :patient_id, :professional_id, :clinic_unit_id, :starts_at, :duration_minutes,
               :walk_in, :return_visit, :notes, :created_via, :payer, :allow_duplicate,
               :clinic_procedure_id, :clinic_insurer_id, :clinic_insurance_plan_id, :clinic_private_payment_method_id,
               { procedures: %i[clinic_procedure_id clinic_insurer_id clinic_insurance_plan_id clinic_private_payment_method_id payer] }].freeze

  # A professional login confirms, attends and marks no-shows on their own appointments only.
  allow_professional :confirm, :attend, :no_show
  before_action :fetch_appointment, except: %i[index create]
  before_action -> { authorize_native(@appointment || Appointment, query) }

  def index
    patient_scope = patient_filter
    from, to = period(patient_scope)
    return render_invalid_period unless from < to && (patient_scope || to - from <= MAX_DAYS.days)

    scope = filtered(Current.account.appointments.native.where(scheduled_for: from...to))
    scope = scope.merge(patient_scope) if patient_scope
    scope = scope.open if params[:status] == 'open'
    @appointments = scope.includes(:account, :conversation, :professional, :clinic_unit, :procedures, contact: :patient)
                         .order(:scheduled_for, :id)
  end

  def create
    with_idempotency('create') do
      @appointment = Agenda::BookingService.new(account: Current.account, params: booking_params, user: Current.user, ai: ai_caller?).perform
      render :show
      @appointment
    end
  end

  def update
    book
  end

  def reschedule
    with_idempotency("reschedule:#{@appointment.id}") { book(reschedule: true) }
  end

  STATUS_ACTIONS.each do |action|
    define_method(action) do
      Agenda::StatusChangeService.new(appointment: @appointment, action: action, user: Current.user, reason: params[:reason],
                                      ai: ai_caller?).perform
      render :show
    end
  end

  private

  def query
    case action_name
    when 'index' then :index?
    when 'create' then :create?
    else :update?
    end
  end

  def fetch_appointment
    @appointment = Current.account.appointments.native.find(params[:id])
  end

  def book(reschedule: false)
    Agenda::BookingService.new(account: Current.account, params: booking_params, appointment: @appointment, user: Current.user,
                               reschedule: reschedule, ai: ai_caller?).perform
    render :show
    @appointment
  end

  def booking_params
    params.permit(*PERMITTED)
  end

  # The appointments of one patient: by contact, by the conversation's contact or by the patient's.
  def patient_filter
    return if PATIENT_FILTERS.none? { |key| params[key].present? }

    Appointment.where(contact_id: patient_contact_id)
  end

  def patient_contact_id
    account = Current.account
    return account.contacts.find(params[:contact_id]).id if params[:contact_id].present?
    return account.conversations.find_by!(display_id: params[:conversation_display_id]).contact_id if params[:conversation_display_id].present?

    account.patients.find(params[:patient_id]).contact_id
  end

  # With a patient filter the period is optional: today to +PATIENT_DAYS.
  def period(patient_scope)
    zone = agenda_zone(params[:clinic_unit_id])
    from = params[:from].present? ? time_param(params[:from], 'from', zone) : (patient_scope && zone.today.in_time_zone(zone))
    to = params[:to].present? ? time_param(params[:to], 'to', zone, end_of_day: true) : (patient_scope && (from + PATIENT_DAYS.days))
    raise Agenda::TimeParam::Invalid, I18n.t('agenda.errors.time_without_offset', field: 'from') unless from && to

    [from, to]
  end

  def time_param(value, field, zone, end_of_day: false)
    return Agenda::TimeParam.parse!(value, field) unless value.to_s.match?(/\A\d{4}-\d{2}-\d{2}\z/)

    date = Date.iso8601(value)
    (end_of_day ? date + 1 : date).in_time_zone(zone)
  rescue Date::Error
    raise Agenda::TimeParam::Invalid, I18n.t('agenda.errors.time_without_offset', field: field)
  end

  def filtered(scope)
    scope = scope.where(professional_id: params[:professional_id]) if params[:professional_id].present?
    scope = scope.where(clinic_unit_id: params[:clinic_unit_id]) if params[:clinic_unit_id].present?
    scope
  end

  def render_invalid_period
    render json: { error: I18n.t('agenda.errors.invalid_slots_period', days: MAX_DAYS), code: 'invalid_period' }, status: :unprocessable_entity
  end
end
