# GET /agenda/slots: the free slots of the native Agenda (Agenda::SlotsService), for the booking
# screen and for n8n. `from` and `to` are dates (yyyy-mm-dd, both included, up to 14 days); the
# slot length is `duration_minutes`, else the duration of `clinic_procedure_id`, else 30 minutes.
# Optional `professional_id` and `clinic_unit_id`. Times answer in the unit's time zone with the
# offset. Padrão plan only (NativeAppointmentPolicy).
class Api::V1::Accounts::AgendaSlotsController < Api::V1::Accounts::BaseController
  include NativeAgenda

  include RequiresCapability
  requires_capability 'module.erp_agenda'

  before_action -> { authorize_native(Appointment, :create?) }

  def index
    from = Date.iso8601(params[:from].to_s)
    to = Date.iso8601(params[:to].to_s)
    unless from <= to && (to - from) < Agenda::SlotsService::MAX_DAYS
      return render_error('invalid_slots_period',
                          days: Agenda::SlotsService::MAX_DAYS)
    end
    return render_error('invalid_duration') unless duration.between?(5, 480)

    render json: { payload: Agenda::SlotsService.new(account: Current.account, from: from, to: to, duration: duration,
                                                     professional_id: params[:professional_id], clinic_unit_id: params[:clinic_unit_id]).perform }
  rescue Date::Error
    render_error('invalid_slots_period', days: Agenda::SlotsService::MAX_DAYS)
  end

  private

  def duration
    @duration ||= if params[:duration_minutes].present?
                    params[:duration_minutes].to_i
                  elsif params[:clinic_procedure_id].present?
                    ClinicProcedure.joins(:clinic_unit).where(clinic_units: { account_id: Current.account.id })
                                   .find(params[:clinic_procedure_id]).duration_minutes || Agenda::BookingService::PROCEDURE_DURATION
                  else
                    Agenda::BookingService::PROCEDURE_DURATION
                  end
  end

  def render_error(key, **)
    render json: { error: I18n.t("agenda.errors.#{key}", **), code: key }, status: :unprocessable_entity
  end
end
