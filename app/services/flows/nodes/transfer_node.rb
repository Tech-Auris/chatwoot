# Transferir para a equipe: message and note first (so they still go out as the
# flow's), then the team/agent; the AI stays off and the flow ends.
class Flows::Nodes::TransferNode < Flows::Nodes::BaseNode
  def enter
    runner.ensure_conversation!
    send_text(data['message']) if data['message'].present?
    send_note(data['note'])
    assign
    finish(:handed_to_team)
  end

  private

  def assign # rubocop:disable Metrics/AbcSize
    team = conversation.account.teams.find_by(id: data['team_id']) if data['team_id'].present?
    agent = conversation.inbox.assignable_agents.find { |user| user.id == data['agent_id'].to_i } if data['agent_id'].present?
    attributes = {}
    attributes[:team_id] = team.id if team
    attributes[:assignee_id] = agent.id if agent
    conversation.update!(attributes) if attributes.any?
  end # rubocop:enable Metrics/AbcSize
end
