# Secretária Auris: hands the conversation to the Secretária (AI on) and waits
# there, sending nothing. The AI is turned on only when the conversation would
# have it on without the flow: it was on when the flow took over, the Secretária
# serves the inbox and nothing forces it off (Conversation#secretary_can_answer?).
# The AI going off by anyone but the flow is the Secretária transferring: the
# flow follows "Quando a Secretária transferir" or, unconnected, ends untouched.
class Flows::Nodes::SecretaryNode < Flows::Nodes::BaseNode
  def enter
    runner.ensure_conversation!
    send_text(data['message']) if data['message'].present?
    send_note(data['note'])

    reason = unavailable_reason
    return unavailable(reason) if reason

    runner.turn_ai(true)
    runner.release_conversation!
    log('secretary_entered')
    Flows::Result.wait(:secretary)
  end

  def on_secretary_transferred(by)
    next_node = version.target_of(node['id'], 'transferred')
    log('secretary_transferred', by: by[:by], by_name: by[:by_name], next_node_name: next_node&.dig('data', 'name'))
    next_node ? continue('transferred') : finish(:secretary_transferred)
  end

  private

  def unavailable_reason
    return :ai_off_before unless execution.ai_enabled_before?

    conversation.reload.secretary_unavailable_reason
  end

  def unavailable(reason)
    log('secretary_unavailable', reason: reason)
    hand_to_schedule_team if reason == :schedule
    connected?('transferred') ? continue('transferred') : finish(:secretary_unavailable)
  end

  # Same handoff the AI-off hours do (Conversations::AiAutoOffService).
  def hand_to_schedule_team
    team = conversation.inbox.ai_schedule_team
    conversation.update!(team: team) if team && conversation.team_id != team.id
  end
end
