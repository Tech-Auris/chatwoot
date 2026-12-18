# The native Agenda's appointments (Prontuário Auris, Padrão plan), for the Agenda screen and for
# n8n with a user token. Times go in and out as ISO 8601 with the offset; one without is refused.
#   GET  /appointments?from&to[&professional_id&clinic_unit_id]  every appointment of the period
#   POST /appointments, PATCH /appointments/:id                   book / edit (Agenda::BookingService)
#   POST /appointments/:id/reschedule                             new time, status "rescheduled"
#   POST /appointments/:id/(confirm|arrive|attend|no_show|cancel) Agenda::StatusChangeService
# Writing needs the Padrão plan and an appointment not mirrored from the clinic's ERP
# (NativeAppointmentPolicy); the sync endpoints (funnel move, conversations/:id/appointments) are
# the ones n8n keeps using on the Free plan.
class Api::V1::Accounts::NativeAppointmentsController < Api::V1::Accounts::BaseController
  include NativeAgenda

  MAX_DAYS = 31
  STATUS_ACTIONS = %w[confirm arrive attend no_show cancel].freeze
  PERMITTED = [:contact_id, :conversation_display_id, :patient_id, :professional_id, :clinic_unit_id, :starts_at, :duration_minutes,
               :walk_in, :return_visit, :notes, :created_via,
               { procedures: %i[clinic_procedure_id clinic_insurer_id clinic_insurance_plan_id clinic_private_payment_method_id] }].freeze

  # A professional login confirms, attends and marks no-shows on their own appointments only.
  allow_professional :confirm, :attend, :no_show
  before_action :fetch_appointment, except: %i[index create]
  before_action -> { authorize_native(@appointment || Appointment, query) }

  def index
    from = Agenda::TimeParam.parse!(params[:from], 'from')
    to = Agenda::TimeParam.parse!(params[:to], 'to')
    return render_invalid_period unless from < to && to - from <= MAX_DAYS.days

    @appointments = filtered(Current.account.appointments.where(scheduled_for: from...to))
                    .includes(:contact, :conversation, :professional, :clinic_unit, :procedures).order(:scheduled_for, :id)
  end

  def create
    @appointment = Agenda::BookingService.new(account: Current.account, params: booking_params, user: Current.user).perform
    render :show
  end

  def update
    book
  end

  def reschedule
    book(reschedule: true)
  end

  STATUS_ACTIONS.each do |action|
    define_method(action) do
      Agenda::StatusChangeService.new(appointment: @appointment, action: action, user: Current.user, reason: params[:reason]).perform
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
    @appointment = Current.account.appointments.find(params[:id])
  end

  def book(reschedule: false)
    Agenda::BookingService.new(account: Current.account, params: booking_params, appointment: @appointment, user: Current.user,
                               reschedule: reschedule).perform
    render :show
  end

  def booking_params
    params.permit(*PERMITTED)
  end

  def filtered(scope)
    scope = scope.where(professional_id: params[:professional_id]) if params[:professional_id].present?
    scope = scope.where(clinic_unit_id: params[:clinic_unit_id]) if params[:clinic_unit_id].present?
    scope
  end

  def render_invalid_period
    render json: { error: I18n.t('agenda.errors.invalid_slots_period', days: MAX_DAYS) }, status: :unprocessable_entity
  end
end
