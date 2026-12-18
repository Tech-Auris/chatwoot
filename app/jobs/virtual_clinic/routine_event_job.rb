# Runs the routines waiting for an event, once per window of
# VirtualClinic::RoutineEvents, with how many times it happened.
class VirtualClinic::RoutineEventJob < ApplicationJob
  queue_as :auris_agents

  def perform(account_id, event_key)
    account = Account.find_by(id: account_id)
    return unless account

    batch = VirtualClinic::RoutineEvents.take(account, event_key)
    return if batch[:count].zero?

    context = I18n.with_locale(account.locale) { context_for(event_key, batch) }
    account.virtual_clinic_routines.active.on_event.where(event_key: event_key).find_each do |routine|
      routine.update!(last_run_at: Time.current)
      VirtualClinic::RoutineRunner.new(routine, context: context).perform
    end
  end

  private

  def context_for(event_key, batch)
    I18n.t('virtual_clinic.routines.event_context', event: I18n.t("virtual_clinic.routines.events.#{event_key}"),
                                                    count: batch[:count], ids: batch[:ids].join(', ').presence || '-')
  end
end
