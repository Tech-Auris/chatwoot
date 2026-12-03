# Tabela de horários: the range (weekdays + from/to, local time of the inbox)
# the current time falls in, or "Padrão"; or, with the inbox-hours shortcut,
# "Aberto"/"Fechado" from the inbox's working hours.
class Flows::Nodes::ScheduleNode < Flows::Nodes::BaseNode
  # [handle, range name]; also read by Flows::StartService to walk to the Secretária.
  def self.choose(inbox, data)
    clock = Flows::Clock.new(inbox)
    return [clock.open_at?(clock.now) ? 'open' : 'closed', nil] if data['mode'] == 'inbox_hours'

    range = Array(data['ranges']).find { |candidate| covers?(candidate, clock.now) }
    range ? ["range_#{range['id']}", range['name']] : ['default', nil]
  end

  def self.covers?(range, now)
    return false unless Array(range['days']).map(&:to_i).include?(now.wday)

    from = minutes(range['from'])
    to = minutes(range['to'])
    to = 24 * 60 if to.zero?
    current = (now.hour * 60) + now.min
    current >= from && current < to
  end

  def self.minutes(hhmm)
    hour, min = hhmm.to_s.split(':').map(&:to_i)
    (hour.to_i * 60) + min.to_i
  end

  def enter
    handle, name = self.class.choose(conversation.inbox, data)
    log('branch_taken', branch_name: name.presence || I18n.t("flows.branch.#{handle}", default: handle))
    continue(handle)
  end
end
