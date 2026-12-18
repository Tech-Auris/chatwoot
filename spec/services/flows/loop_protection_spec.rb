require 'rails_helper'

# Incident of 18/12/2026: two flows on conversation_updated undoing each other's change ("Conversa
# resolvida" took the agent out, "Atribuir IA" put one back) started each other forever and flooded
# the critical queue for every account.
RSpec.describe 'Flows loop protection' do # rubocop:disable RSpec/DescribeClass
  let(:account) { create(:account, locale: 'en', ai_status_uses_attribute: true) }
  let(:inbox) { create(:inbox, account: account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:team) { create(:team, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, assignee: agent, team: team) }

  before do
    create(:inbox_member, user: agent, inbox: inbox)
    create(:team_member, team: team, user: agent)
    enable_flow_builder(account)
    Redis::Alfred.with { |conn| conn.scan_each(match: 'FLOW::*').each { |key| conn.del(key) } }
  end

  after { Current.reset }

  def event_flow(conditions, actions)
    published_flow(account: account,
                   trigger: { type: 'event', event: { event_name: 'conversation_updated', conditions: conditions } },
                   nodes: [{ id: 'n_crm', type: 'crm_action', data: { actions: actions } }, { id: 'n_end', type: 'end' }],
                   edges: [%w[start out n_crm], %w[n_crm out n_end]])
  end

  def condition(key, operator, values = [])
    { attribute_key: key, filter_operator: operator, values: values, query_operator: nil }
  end

  # Runs the queued events round by round, as Sidekiq would (a block would run them nested, inside the
  # flow that caused them); more rounds than a chain of flows can take is a loop.
  def run_events
    10.times do
      return if enqueued_jobs.none? { |job| job['job_class'] == 'EventDispatcherJob' }

      perform_enqueued_jobs(only: EventDispatcherJob)
    end
    raise 'flows are starting each other'
  end

  def start(flow)
    Flows::StartService.new(flow: flow, conversation: conversation, started_by: :trigger).perform
  end

  describe 'two flows undoing each other on conversation_updated' do
    let!(:assign_ai) do
      event_flow([condition('assignee_id', 'is_not_present')], [{ action_name: 'assign_agent', action_params: [agent.id] }])
    end
    let!(:resolved) do
      event_flow([condition('status', 'equal_to', ['resolved'])],
                 [{ action_name: 'enable_ai', action_params: [] }, { action_name: 'assign_agent', action_params: ['nil'] },
                  { action_name: 'assign_team', action_params: ['nil'] }])
    end

    it 'stops the second flow in a row: no flow starts from the change of a flow started by another flow' do
      conversation.update!(status: :resolved)
      run_events

      expect(resolved.executions.count).to eq(1)
      expect(resolved.executions.first.chain_depth).to eq(1)
      expect(assign_ai.executions.pluck(:context).map { |context| context['chain_depth'] }.uniq).to eq([2])
      expect(conversation.reload).to have_attributes(status: 'resolved', assignee_id: agent.id)
      expect([resolved.reload, assign_ai.reload]).to all(be_active)
    end
  end

  it 'lets flows start each other, but never more than two in a row' do
    first = event_flow([condition('status', 'equal_to', ['resolved'])], [{ action_name: 'change_priority', action_params: ['high'] }])
    second = event_flow([condition('priority', 'equal_to', ['high'])], [{ action_name: 'remove_assigned_agent', action_params: [] }])
    third = event_flow([condition('assignee_id', 'is_not_present')], [{ action_name: 'add_label', action_params: ['terceiro'] }])

    conversation.update!(status: :resolved)
    run_events

    depths = FlowExecution.where(flow: [first, second, third]).map(&:chain_depth)
    expect(depths.tally).to eq(1 => 3, 2 => 6)
    expect(conversation.reload).to have_attributes(priority: 'high', assignee_id: nil, label_list: ['terceiro'])
  end

  it 'never starts a flow from its own change' do
    flow = event_flow([condition('status', 'equal_to', ['open'])], [{ action_name: 'add_label', action_params: ['x'] }])

    conversation.update!(priority: :high)
    run_events

    expect(flow.executions.count).to eq(1)
  end

  describe 'one run of a flow per conversation at a time' do
    let(:flow) { event_flow([], [{ action_name: 'add_label', action_params: ['x'] }]) }

    it 'does not start the flow while another start holds the lock' do
      Redis::Alfred.set(format(Redis::RedisKeys::FLOW_START_LOCK, flow_id: flow.id, conversation_id: conversation.id), 'other', ex: 30)

      expect(start(flow).reason).to eq(:already_running)
      expect(flow.executions.count).to eq(0)
    end

    it 'does not start the flow while a run is unfinished on the conversation' do
      first = start(flow)
      second = start(flow)

      expect(first).to be_started
      expect(second.reason).to eq(:already_running)
      expect(flow.executions.count).to eq(1)

      run_flow_jobs
      expect(start(flow)).to be_started
    end

    it 'keeps starting a flow without a loop-prone trigger, like a webhook one' do
      webhook = published_flow(account: account, trigger: { type: 'webhook' },
                               nodes: [{ id: 'n_crm', type: 'crm_action', data: { actions: [{ action_name: 'add_label', action_params: ['x'] }] } },
                                       { id: 'n_end', type: 'end' }],
                               edges: [%w[start out n_crm], %w[n_crm out n_end]])

      2.times { start(webhook) }
      expect(webhook.executions.count).to eq(2)
    end
  end

  describe 'circuit breaker' do
    let(:flow) { event_flow([], [{ action_name: 'add_label', action_params: ['x'] }]) }

    it 'pauses the flow once it starts too often on one conversation, until someone turns it back on' do
      with_modified_env(FLOW_BREAKER_CONVERSATION_LIMIT: '2') do
        2.times do
          expect(start(flow)).to be_started
          run_flow_jobs
        end

        expect(start(flow).reason).to eq(:loop_suspected)
      end

      expect(flow.reload).to have_attributes(status: 'paused', auto_paused_reason: 'loop_suspected')
      expect(flow.trigger_rule.active).to be(false)
      expect(start(flow).reason).to eq(:paused)

      flow.update!(status: :active)
      expect(flow.reload).to have_attributes(auto_paused_at: nil, auto_paused_reason: nil)
    end

    it 'pauses the flow once it starts too often across the account' do
      other = create(:conversation, account: account, inbox: inbox)

      with_modified_env(FLOW_BREAKER_FLOW_LIMIT: '1') do
        expect(start(flow)).to be_started
        expect(Flows::StartService.new(flow: flow, conversation: other, started_by: :trigger).perform.reason).to eq(:loop_suspected)
      end

      expect(flow.reload).to be_paused
    end
  end

  it 'assigning the agent already assigned dispatches nothing and writes no activity' do
    expect(conversation.reload).to have_attributes(assignee_id: agent.id, team_id: team.id)
    allow(Rails.configuration.dispatcher).to receive(:dispatch).and_call_original

    expect do
      ActionService.new(conversation).assign_agent([agent.id])
      ActionService.new(conversation).assign_team([team.id])
      ActionService.new(conversation).enable_ai([])
    end.not_to have_enqueued_job(Conversations::ActivityMessageJob)

    expect(Rails.configuration.dispatcher).not_to have_received(:dispatch)
  end
end
