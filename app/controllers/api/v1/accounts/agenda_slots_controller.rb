# GET /agenda/slots: the free slots of the native Agenda (Agenda::SlotsService), for the booking
# screen and for n8n. `from` and `to` are dates (yyyy-mm-dd, both included, up to 14 days, or 31
# with a `limit`); the slot length is `duration_minutes`, else the duration of
# `clinic_procedure_id`, else 30 minutes. Times answer in the unit's time zone with the offset,
# plus `date`, `weekday` and `time` ready for the AI.
#
# Filters for the Agenda Agent: `professional_id` and `clinic_unit_id` (one or a comma list),
# `clinic_procedure_id` (who performs it), `payer` (particular | insurance) with
# `clinic_insurer_id` + `clinic_insurance_plan_id`, `patient_age`, `weekdays` ("seg,qua" or "1,3"),
# `period` (manha | tarde | noite), `after` ("HH:MM"), `limit` and `per_day`. `for=ai` (always for
# the account's AI user) refuses a procedure the AI doesn't book and caps the answer at 30 slots, 6
# per professional a day. `meta` tells the period searched, whether the list was cut, and, when
# empty, why (`empty_reason`) and the next date with a slot (`next_available_date`, up to 90 days).
# Padrão plan only (NativeAppointmentPolicy).
class Api::V1::Accounts::AgendaSlotsController < Api::V1::Accounts::BaseController
  include NativeAgenda

  include RequiresCapability
  requires_capability 'module.erp_agenda'

  AI_LIMIT = 30
  AI_PER_DAY = 6
  MAX_LIMIT = 200

  before_action -> { authorize_native(Appointment, :create?) }

  def index
    from = Date.iso8601(params[:from].to_s)
    to = Date.iso8601(params[:to].to_s)
    return render_error('invalid_slots_period', days: max_days) unless from <= to && (to - from) < max_days

    refusal = refused_filter
    return render_error(refusal) if refusal

    service = Agenda::SlotsService.new(account: Current.account, from: from, to: to, duration: duration, **filters)
    render json: { payload: service.perform, meta: meta(service, from, to) }
  rescue Date::Error
    render_error('invalid_slots_period', days: max_days)
  end

  private

  def refused_filter
    return 'invalid_duration' unless duration.between?(5, 480)
    return 'procedure_not_ai_bookable' if for_ai? && procedure && !procedure.ai_bookable?

    'insurer_required' if params[:payer] == 'insurance' && insurer.nil?
  end

  def filters
    {
      professional_id: id_list(:professional_id), clinic_unit_id: id_list(:clinic_unit_id), procedure: procedure, insurer: insurer,
      plan: plan, patient_age: params[:patient_age].presence&.to_i, weekdays: weekdays, period: period, after: after,
      limit: limit, per_day: params[:per_day].presence&.to_i || (for_ai? ? AI_PER_DAY : nil)
    }
  end

  def weekdays
    Agenda::LocalTime.weekdays(params[:weekdays]) if params[:weekdays].present?
  end

  def after
    params[:after] if params[:after].to_s.match?(/\A\d{2}:\d{2}\z/)
  end

  def plan
    insurer.plans.find(params[:clinic_insurance_plan_id]) if insurer && params[:clinic_insurance_plan_id].present?
  end

  def period
    value = I18n.transliterate(params[:period].to_s.strip.downcase)
    value if Agenda::SlotsService::PERIODS.key?(value)
  end

  def meta(service, from, to)
    { searched_from: from.iso8601, searched_to: to.iso8601, truncated: service.truncated?,
      empty_reason: service.empty_reason, next_available_date: service.next_available_date }
  end

  def for_ai?
    params[:for] == 'ai' || ai_caller?
  end

  def limit
    value = params[:limit].presence&.to_i || (for_ai? ? AI_LIMIT : nil)
    value&.clamp(1, MAX_LIMIT)
  end

  def max_days
    limit ? Agenda::SlotsService::MAX_DAYS_WITH_LIMIT : Agenda::SlotsService::MAX_DAYS
  end

  def id_list(key)
    params[key].to_s.split(',').map(&:strip).compact_blank.presence
  end

  def clinic_procedures
    ClinicProcedure.joins(:clinic_unit).where(clinic_units: { account_id: Current.account.id })
  end

  def procedure
    @procedure ||= clinic_procedures.find(params[:clinic_procedure_id]) if params[:clinic_procedure_id].present?
  end

  def insurer
    return if params[:payer] == 'particular' || params[:clinic_insurer_id].blank?

    @insurer ||= ClinicInsurer.joins(:clinic_unit).where(clinic_units: { account_id: Current.account.id }).find(params[:clinic_insurer_id])
  end

  def duration
    @duration ||= if params[:duration_minutes].present?
                    params[:duration_minutes].to_i
                  elsif procedure
                    procedure.duration_minutes || Agenda::BookingService::PROCEDURE_DURATION
                  else
                    Agenda::BookingService::PROCEDURE_DURATION
                  end
  end

  def render_error(key, **)
    render json: { error: I18n.t("agenda.errors.#{key}", **), code: key }, status: :unprocessable_entity
  end
end
