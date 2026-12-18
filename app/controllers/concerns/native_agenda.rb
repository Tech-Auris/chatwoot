# Shared by the native Agenda endpoints (appointments, slots, blocks): the plan check of
# NativeAppointmentPolicy answered with 403 (Free plan, an appointment mirrored from the
# clinic's ERP, or someone else's agenda for a professional login), and the booking refusals
# answered with 422 and a `code` the screen reads (`conflict`, `blocked`, `outside_schedule`, … see Agenda::BookingService).
module NativeAgenda
  extend ActiveSupport::Concern

  included do
    rescue_from Agenda::BookingService::Refused, with: :render_refused
    rescue_from Agenda::TimeParam::Invalid, with: :render_invalid_time
  end

  private

  def authorize_native(record, query)
    policy = NativeAppointmentPolicy.new(pundit_user, record)
    return if policy.public_send(query)

    render_native_refusal(refusal_key(record))
  end

  def refusal_key(record)
    return 'mirrored_read_only' if record.is_a?(Appointment) && record.mirrored?
    return 'not_own' if Current.account.erp_enabled? && Current.account_user&.professional?

    'padrao_only'
  end

  def render_native_refusal(key)
    render json: { error: I18n.t("agenda.errors.#{key}"), code: key }, status: :forbidden
  end

  def render_refused(error)
    render json: { error: error.message, code: error.code }, status: :unprocessable_entity
  end

  def render_invalid_time(error)
    render json: { error: error.message, code: 'time_without_offset' }, status: :unprocessable_entity
  end
end
