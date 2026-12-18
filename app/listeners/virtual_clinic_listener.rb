# Feeds the event routines of the AI team (VirtualClinic::RoutineEvents):
# an outgoing message that failed to send.
class VirtualClinicListener < BaseListener
  def message_updated(event)
    message = event.data[:message]
    return unless message.outgoing? && message.failed?
    return unless (event.data[:previous_changes] || {}).with_indifferent_access.key?(:status)

    VirtualClinic::RoutineEvents.publish(message.account, 'send_failed', subject_id: message.conversation&.display_id)
  end
end
