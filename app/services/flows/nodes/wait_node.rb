# Espera: for a duration (up to 30 days), until the inbox's next working hours,
# or until a time of day. The AI stays off meanwhile. A reply during the wait
# follows "Paciente respondeu" or, unconnected, the flow's no-reply fallback.
class Flows::Nodes::WaitNode < Flows::Nodes::BaseNode
  MAX_DURATION = 30.days
  UNITS = { 'minutes' => 1.minute, 'hours' => 1.hour, 'days' => 1.day }.freeze

  def enter
    due_at = compute_due_at
    return continue('timeout') if due_at.nil? || due_at <= Time.current

    Flows::Result.wait(:time, due_at: due_at)
  end

  def on_timeout
    continue('timeout')
  end

  # Unconnected, a reply ends a run that holds the conversation through the no-reply fallback (the
  # patient must not be left alone with the AI off); a background run keeps waiting.
  def on_reply(_message)
    return continue('replied') if connected?('replied')
    return runner.fallback_result(settings.dig('no_reply', 'fallback'), :no_reply) if execution.takeover?

    Flows::Result.wait(:time, due_at: execution.due_at)
  end

  private

  def compute_due_at
    case data['mode']
    when 'working_hours' then clock.next_opening
    when 'until_time' then clock.next_time(data['time'], weekdays_only: data['weekdays_only'].present?)
    else Time.current + [data['amount'].to_i * UNITS.fetch(data['unit'].to_s, 1.minute), MAX_DURATION].min
    end
  end

  def clock
    @clock ||= Flows::Clock.new(conversation&.inbox, account: flow.account)
  end
end
