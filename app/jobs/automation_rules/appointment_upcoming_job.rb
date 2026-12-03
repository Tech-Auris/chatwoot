# Automations "Consulta em N horas" (event `appointment_upcoming`, flow builder
# accounts): every 5 minutes, runs each rule once per open appointment whose
# time is now N hours away, on the appointment's conversation. The once-only
# guard is a terminal AutomationRulePendingExecution keyed on the appointment.
# An appointment booked closer than N hours ahead is not caught up.
class AutomationRules::AppointmentUpcomingJob < ApplicationJob
  queue_as :scheduled_jobs

  WINDOW = 15.minutes

  def perform
    AutomationRule.active.where(event_name: AutomationRule::APPOINTMENT_UPCOMING_EVENT).where.not(execution_delay: nil)
                  .includes(:account).find_each do |rule|
      next unless rule.account.feature_flow_builder?

      upcoming(rule).find_each { |appointment| fire(rule, appointment) }
    end
  end

  private

  def upcoming(rule)
    target = Time.current + rule.execution_delay.minutes
    Appointment.open.where(account_id: rule.account_id, scheduled_for: (target - WINDOW)..target)
               .where(scheduled_for: Time.current..).includes(:conversation)
  end

  def fire(rule, appointment)
    conversation = appointment.conversation
    return unless claim(rule, appointment)
    return if rule.conditions.present? && !::AutomationRules::ConditionsFilterService.new(rule, conversation).perform

    ::AutomationRules::ActionService.new(rule, rule.account, conversation).perform
  rescue StandardError => e
    ChatwootExceptionTracker.new(e, account: rule.account).capture_exception
  end

  def claim(rule, appointment)
    AutomationRulePendingExecution.create!(automation_rule: rule, conversation: appointment.conversation, account_id: rule.account_id,
                                           episode_key: "appointment:#{appointment.id}", due_at: Time.current, status: :executed)
    true
  rescue ActiveRecord::RecordNotUnique
    false
  end
end
