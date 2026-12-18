# Moves the conversation linked to a native appointment to the funnel stage of what happened to it
# (booked, rescheduled, confirmed, attended, no-show), so the home, the funnel, the campaigns and
# the conversions read the Agenda like they read the sync. Nothing to do without a conversation,
# when the lead is already there or when the account's funnel has no such active stage.
module Agenda::FunnelSync
  STAGES = {
    'scheduled' => 'Agendado',
    'rescheduled' => 'Reagendado',
    'confirmed' => 'Confirmado',
    'no_show' => 'No-Show',
    'attended' => 'Comparecimento (ganho)'
  }.freeze

  def self.move(appointment, user:)
    conversation = appointment.conversation
    stage_name = STAGES[appointment.status]
    return if conversation.nil? || stage_name.nil? || conversation.funnel_stage&.name == stage_name
    return unless FunnelStage.active.exists?(name: stage_name)

    Funnel::MoveConversationService.new(
      account: appointment.account, conversation_display_id: conversation.display_id,
      target_stage_name: stage_name, user: user, source: 'agenda'
    ).perform
  end
end
