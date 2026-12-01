require 'rails_helper'

RSpec.describe Flows::AutomationMigrator do
  let(:account) { create(:account, locale: 'en') }
  let(:conversation) { create(:conversation, account: account) }
  let!(:rule) do
    create(:automation_rule, account: account, name: 'Etiqueta VIP', event_name: 'conversation_updated', active: true,
                             conditions: [{ attribute_key: 'status', filter_operator: 'equal_to', values: ['open'], query_operator: nil }],
                             actions: [{ action_name: 'add_label', action_params: ['vip'] },
                                       { action_name: 'change_priority', action_params: ['high'] }])
  end

  before { enable_flow_builder(account) }

  after { Current.reset }

  it 'turns each rule into a flow with the same trigger and actions, and the rule into its hidden trigger' do
    report = described_class.new(account).perform
    flow = Flow.find(report[:migrated].first[:flow_id])

    expect(flow).to have_attributes(name: 'Etiqueta VIP', status: 'active')
    expect(flow.published_version.trigger['event']).to include('event_name' => 'conversation_updated')
    expect(flow.published_version.node('n_actions')['data']['actions'].pluck('action_name')).to eq(%w[add_label change_priority])
    expect(rule.reload).to have_attributes(flow_id: flow.id, actions: [{ 'action_name' => 'start_flow', 'action_params' => [flow.id] }])
    expect(Flows::GraphValidator.new(flow).errors).to be_empty
  end

  it "names the blocks in the account's language" do
    account.update!(locale: 'pt_BR')
    flow = Flow.find(described_class.new(account).perform[:migrated].first[:flow_id])
    expect(flow.published_version.node('n_actions')['data']['name']).to eq(I18n.t('flows.migration.actions_name', locale: :pt_BR))
  end

  it 'behaves like the rule did' do
    described_class.new(account).perform
    AutomationRules::ActionService.new(rule.reload, account, conversation).perform
    run_flow_jobs

    expect(conversation.reload).to have_attributes(label_list: ['vip'], priority: 'high')
  end

  it 'turns the AI off before the message reaches the Secretária, as the rule did (instant flows run inline)' do
    rule.update!(event_name: 'message_created',
                 conditions: [{ attribute_key: 'message_type', filter_operator: 'equal_to', values: ['incoming'], query_operator: nil }],
                 actions: [{ action_name: 'disable_ai', action_params: [] }])
    described_class.new(account).perform
    message = create(:message, conversation: conversation, account: account, message_type: :incoming)
    ai_seen_by_secretary = nil
    allow(WebhookListener.instance).to receive(:message_created) do |event|
      ai_seen_by_secretary = event.data[:message].conversation.reload.ai_status_enabled?
    end

    AsyncDispatcher.new.tap(&:load_listeners).publish_event(Events::Types::MESSAGE_CREATED, Time.zone.now, message: message)

    expect(ai_seen_by_secretary).to be(false)
    expect(ActiveJob::Base.queue_adapter.enqueued_jobs.map { |job| job['job_class'] }).not_to include('Flows::RunJob')
  end

  it 'moves a rule once when two migrations of the account overlap' do
    stale = AutomationRule.find(rule.id)
    described_class.new(account).perform

    expect(described_class.new(account).send(:migrate, stale)).to be_nil
    expect(account.flows.count).to eq(1)
  end

  it 'leaves a flow that waits to the background' do
    version = Flow.find(described_class.new(account).perform[:migrated].first[:flow_id]).published_version
    expect(version.instant?).to be(true)

    version.graph['nodes'] << { 'id' => 'n_wait', 'type' => 'wait', 'data' => { 'mode' => 'duration', 'amount' => 1, 'unit' => 'hours' } }
    expect(version.instant?).to be(false)
  end

  it 'keeps the waits already armed on a delayed rule and is idempotent' do
    rule.update!(execution_delay: 60)
    pending = AutomationRulePendingExecution.create!(automation_rule: rule, conversation: conversation, account: account,
                                                     episode_key: 'status:x', due_at: 1.hour.from_now)
    2.times { described_class.new(account).perform }

    expect(AutomationRulePendingExecution.exists?(pending.id)).to be(true)
    expect(account.flows.count).to eq(1)
  end

  it 'keeps the rule as it was, and the restorer brings it back once the flag is off' do
    rule.update!(execution_delay: 60)
    pending = AutomationRulePendingExecution.create!(automation_rule: rule, conversation: conversation, account: account,
                                                     episode_key: 'status:x', due_at: 1.hour.from_now)
    flow = Flow.find(described_class.new(account).perform[:migrated].first[:flow_id])
    expect(rule.reload.flow_backup).to include('name' => 'Etiqueta VIP', 'execution_delay' => 60)

    expect { Flows::AutomationRestorer.new(account).perform }.to raise_error(ArgumentError)

    account.disable_features!('flow_builder')
    report = Flows::AutomationRestorer.new(account.reload).perform

    expect(report[:restored]).to eq([{ rule_id: rule.id, flow_id: flow.id, name: 'Etiqueta VIP' }])
    expect(rule.reload).to have_attributes(flow_id: nil, flow_backup: nil, active: true, execution_delay: 60,
                                           actions: [{ 'action_name' => 'add_label', 'action_params' => ['vip'] },
                                                     { 'action_name' => 'change_priority', 'action_params' => ['high'] }])
    expect(flow.reload).to be_deleted
    expect(AutomationRulePendingExecution.exists?(pending.id)).to be(true)
  end
end
