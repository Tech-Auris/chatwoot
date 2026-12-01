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
