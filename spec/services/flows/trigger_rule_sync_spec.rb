require 'rails_helper'

RSpec.describe Flows::TriggerRuleSync do
  let(:account) { create(:account, locale: 'en') }
  let(:conversation) { create(:conversation, account: account) }
  let(:event) do
    { event_name: 'conversation_created', execution_delay: nil, execution_delay_trigger: nil,
      conditions: [{ attribute_key: 'status', filter_operator: 'equal_to', values: ['open'], query_operator: nil }] }
  end
  let(:flow) do
    published_flow(account: account, trigger: { type: 'event', event: event },
                   nodes: [{ id: 'n_crm', type: 'crm_action', data: { actions: [{ action_name: 'add_label', action_params: ['novo'] }] } },
                           { id: 'n_end', type: 'end' }],
                   edges: [%w[start out n_crm], %w[n_crm out n_end]])
  end

  before { enable_flow_builder(account) }

  after { Current.reset }

  it 'keeps a hidden automation rule that starts the flow, active while the flow is' do
    rule = flow.reload.trigger_rule

    expect(rule).to have_attributes(event_name: 'conversation_created', active: true,
                                    actions: [{ 'action_name' => 'start_flow', 'action_params' => [flow.id] }])
    expect(account.automation_rules.standalone).to be_empty

    flow.update!(status: :paused)
    expect(rule.reload.active).to be(false)

    flow.update!(deleted_at: Time.current)
    expect(AutomationRule.exists?(rule.id)).to be(false)
  end

  it 'runs the flow when the event happens and the conditions match' do
    rule = flow.reload.trigger_rule
    expect(AutomationRules::ConditionsFilterService.new(rule, conversation).perform).to be(true)
    AutomationRules::ActionService.new(rule, account, conversation).perform
    run_flow_jobs

    expect(conversation.flow_executions.last).to have_attributes(started_by: 'trigger', ended_reason: 'closed', takeover: false)
    expect(conversation.reload.label_list).to eq(['novo'])
  end

  context 'with a wait ("Cliente não respondeu") whose time changes' do
    let(:event) do
      { event_name: 'message_created', execution_delay: 720, execution_delay_trigger: nil,
        conditions: [{ attribute_key: 'message_type', filter_operator: 'equal_to', values: ['outgoing'], query_operator: 'and' },
                     { attribute_key: 'private_note', filter_operator: 'equal_to', values: [false], query_operator: nil }] }
    end

    before { account.enable_features!('delayed_automations') }

    it 'uses the new time for new waits once published and keeps the ones already armed' do
      rule = flow.reload.trigger_rule
      waiting = create(:message, account: account, conversation: conversation, message_type: :outgoing)
      armed = AutomationRulePendingExecution.schedule(rule: rule, conversation: conversation, message: waiting)
      due_at = armed.due_at

      flow.update!(trigger: flow.trigger.merge('wait' => 'customer_unresponsive',
                                               'event' => flow.trigger['event'].merge('execution_delay' => 480)))
      expect(rule.reload.execution_delay).to eq(720)

      expect(Flows::PublishService.new(flow.reload).perform).to be_success
      expect(flow.reload.trigger_rule.id).to eq(rule.id)
      expect(rule.reload.execution_delay).to eq(480)

      # The conversation already waiting keeps its deadline, and seeing its message again doesn't arm it twice.
      expect(rule.pending_executions.where(conversation: conversation).pluck(:due_at)).to eq([due_at])
      AutomationRulePendingExecution.schedule(rule: rule, conversation: conversation, message: waiting)
      expect(rule.pending_executions.where(conversation: conversation).pluck(:due_at)).to eq([due_at])

      other = create(:conversation, account: account)
      reply = create(:message, account: account, conversation: other, message_type: :outgoing)
      new_wait = AutomationRulePendingExecution.schedule(rule: rule, conversation: other, message: reply)
      expect(new_wait.due_at).to be_within(1.second).of(reply.created_at + 480.minutes)
    end
  end

  it 'only starts a flow in test for contacts with the test label' do
    flow.update!(status: :testing)
    rule = flow.reload.trigger_rule
    AutomationRules::ActionService.new(rule, account, conversation).perform
    expect(conversation.flow_executions).to be_empty

    conversation.update!(label_list: [Flow::TEST_LABEL])
    AutomationRules::ActionService.new(rule, account, conversation.reload).perform
    expect(conversation.flow_executions.count).to eq(1)
  end
end
