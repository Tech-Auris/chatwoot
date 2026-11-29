# The next open appointment of the conversation, for `{{appointment.date}}`,
# `{{appointment.time}}`, `{{appointment.professional_name}}` and
# `{{appointment.procedure_name}}` (flows and automation messages). Built from
# the conversation and loaded only when a template reads it.
class AppointmentDrop < BaseDrop
  def date
    local_time&.strftime('%d/%m')
  end

  def time
    local_time&.strftime('%H:%M')
  end

  def professional_name
    appointment&.professional_name
  end

  def procedure_name
    appointment&.procedure_name
  end

  private

  def appointment
    return @appointment if defined?(@appointment)

    @appointment = @obj&.open_appointments&.where(scheduled_for: Time.current..)&.order(:scheduled_for)&.first
  end

  def local_time
    scheduled_for = appointment&.scheduled_for
    return if scheduled_for.nil?

    zone = @obj.inbox.try(:timezone).presence || 'America/Sao_Paulo'
    scheduled_for.in_time_zone(zone)
  end
end
