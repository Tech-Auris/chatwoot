require 'rails_helper'

RSpec.describe Flows::CrmActionService do
  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:flow) { create(:flow, account: account) }
  let(:execution) do
    flow.update!(published_version: flow.versions.create!(number: 1, graph: flow.draft_graph, trigger: flow.trigger, settings: flow.settings))
    FlowExecution.create!(account: account, flow: flow, flow_version: flow.published_version, conversation: conversation,
                          contact: conversation.contact, started_by: 'manual', started_at: Time.current, context: {})
  end

  def email_teams(team_ids)
    action = { 'action_name' => 'send_email_to_team', 'action_params' => [{ 'team_ids' => team_ids, 'message' => 'Oi' }] }
    node = { 'id' => 'crm', 'type' => 'crm_action', 'data' => { 'actions' => [action] } }
    described_class.new(execution, node).perform
  end

  it 'emails only the teams of the flow account' do
    team = create(:team, account: account)
    foreign = create(:team, account: create(:account))

    expect(TeamNotifications::AutomationNotificationMailer).to receive(:conversation_creation).with(conversation, team, 'Oi').and_call_original
    expect(TeamNotifications::AutomationNotificationMailer).not_to receive(:conversation_creation).with(anything, foreign, anything)
    email_teams([team.id, foreign.id])
  end

  it 'signs the webhook with the automation webhook secret' do
    action = { 'action_name' => 'send_webhook_event', 'action_params' => ['https://example.com'] }
    node = { 'id' => 'crm', 'type' => 'crm_action', 'data' => { 'actions' => [action] } }

    expect(WebhookJob).to receive(:perform_later)
      .with('https://example.com', hash_including(event: start_with('automation_event.')), secret: AutomationRules::WebhookSecret.value)
    described_class.new(execution, node).perform
  end
end
