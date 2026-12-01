require 'rails_helper'

describe AutomationRuleListener do
  let(:listener) { described_class.instance }
  let!(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:conditions_filter_service) { double }
  let(:condition_match) { double }
  let(:action_service) { double }

  before do
    allow(AutomationRules::ConditionsFilterService).to receive(:new).and_return(conditions_filter_service)
    allow(conditions_filter_service).to receive(:perform).and_return(condition_match)
    allow(AutomationRules::ActionService).to receive(:new).and_return(action_service)
    allow(action_service).to receive(:perform)
  end

  describe 'conversation_created' do
    let!(:automation_rule) { create(:automation_rule, event_name: 'conversation_created', account: account) }
    let(:event) do
      Events::Base.new('conversation_created', Time.zone.now, { conversation: conversation,
                                                                changed_attributes: { status: %w[nil Open] } })
    end

    context 'when matching rules are present' do
      it 'calls AutomationRules::ActionService if conditions match' do
        allow(condition_match).to receive(:present?).and_return(true)
        listener.conversation_created(event)
        expect(AutomationRules::ActionService).to have_received(:new).with(automation_rule, account, conversation)
      end

      it 'does not call AutomationRules::ActionService if conditions do not match' do
        allow(condition_match).to receive(:present?).and_return(false)
        listener.conversation_created(event)
        expect(AutomationRules::ActionService).not_to have_received(:new).with(automation_rule, account, conversation)
      end

      it 'calls AutomationRules::ActionService for each rule when multiple rules are present' do
        create(:automation_rule, event_name: 'conversation_created', account: account)
        allow(condition_match).to receive(:present?).and_return(true)
        listener.conversation_created(event)
        expect(AutomationRules::ActionService).to have_received(:new).twice
      end

      it 'does not call AutomationRules::ActionService if performed by automation' do
        event.data[:performed_by] = automation_rule
        allow(condition_match).to receive(:present?).and_return(true)
        listener.conversation_created(event)
        expect(AutomationRules::ActionService).not_to have_received(:new).with(automation_rule, account, conversation)
      end

      it 'does not call AutomationRules::ActionService if conversation has auto_reply in additional_attributes' do
        conversation.additional_attributes = { 'auto_reply' => true }
        allow(condition_match).to receive(:present?).and_return(true)
        listener.conversation_created(event)
        expect(AutomationRules::ActionService).not_to have_received(:new).with(automation_rule, account, conversation)
      end
    end
  end

  describe 'funnel_updated' do
    let!(:automation_rule) { create(:automation_rule, event_name: 'funnel_updated', account: account) }
    let(:event) do
      Events::Base.new('funnel_updated', Time.zone.now, { conversation: conversation })
    end

    it 'calls AutomationRules::ActionService when conditions match' do
      allow(condition_match).to receive(:present?).and_return(true)
      listener.funnel_updated(event)
      expect(AutomationRules::ActionService).to have_received(:new).with(automation_rule, account, conversation)
    end

    it 'skips the ActionService when the event was performed by another rule' do
      event.data[:performed_by] = automation_rule
      allow(condition_match).to receive(:present?).and_return(true)
      listener.funnel_updated(event)
      expect(AutomationRules::ActionService).not_to have_received(:new)
    end

    it 'skips the rules that watch only a clinic pipeline' do
      pipeline = create(:pipeline, account: account)
      automation_rule.update!(conditions: [pipeline_stage_condition(pipeline.stages.first.id)])
      allow(condition_match).to receive(:present?).and_return(true)
      listener.funnel_updated(event)
      expect(AutomationRules::ActionService).not_to have_received(:new)
    end

    it 'cancels the messages that watch a stage the conversation left, keeping the others' do
      allow(condition_match).to receive(:present?).and_return(false)
      stage = create(:funnel_stage)
      conversation.update!(funnel_stage: create(:funnel_stage))
      left = create(:scheduled_message, account: account, inbox: conversation.inbox, conversation: conversation, watched_stage: stage)
      current = create(:scheduled_message, account: account, inbox: conversation.inbox, conversation: conversation,
                                           watched_stage: conversation.funnel_stage)

      listener.funnel_updated(event)

      expect(left.reload.status).to eq('failed')
      expect(current.reload.status).to eq('pending')
    end
  end

  describe 'pipeline_entry_updated' do
    let(:pipeline) { create(:pipeline, account: account) }
    let(:contact) { create(:contact, account: account) }
    let!(:older_conversation) { create(:conversation, account: account, contact: contact, last_activity_at: 2.days.ago) }
    let!(:latest_conversation) { create(:conversation, account: account, contact: contact, last_activity_at: 1.hour.ago) }
    let(:entry) { create(:pipeline_entry, pipeline: pipeline, contact: contact) }
    let(:event) { Events::Base.new('pipeline_entry_updated', Time.zone.now, { entry: entry, new_stage: entry.stage }) }

    before { allow(condition_match).to receive(:present?).and_return(true) }

    it 'runs the Funil atualizado rules on a stage of that pipeline, on the latest conversation of the contact' do
      rule = create(:automation_rule, event_name: 'funnel_updated', account: account,
                                      conditions: [pipeline_stage_condition(pipeline.stages.last.id)])
      listener.pipeline_entry_updated(event)
      expect(AutomationRules::ActionService).to have_received(:new).with(rule, account, latest_conversation)
      expect(AutomationRules::ActionService).not_to have_received(:new).with(rule, account, older_conversation)
    end

    it 'skips the rules of the Agendamento, of another pipeline and without a stage condition' do
      other_pipeline = create(:pipeline, account: account)
      create(:automation_rule, event_name: 'funnel_updated', account: account,
                               conditions: [pipeline_stage_condition(other_pipeline.stages.first.id)])
      create(:automation_rule, event_name: 'funnel_updated', account: account,
                               conditions: [{ 'attribute_key' => 'funnel_stage_id', 'filter_operator' => 'equal_to', 'values' => [1],
                                              'query_operator' => nil }])
      create(:automation_rule, event_name: 'funnel_updated', account: account)
      listener.pipeline_entry_updated(event)
      expect(AutomationRules::ActionService).not_to have_received(:new)
    end

    it 'does nothing when the contact has no conversation' do
      create(:automation_rule, event_name: 'funnel_updated', account: account,
                               conditions: [pipeline_stage_condition(pipeline.stages.first.id)])
      entry.update!(contact: create(:contact, account: account))
      listener.pipeline_entry_updated(event)
      expect(AutomationRules::ActionService).not_to have_received(:new)
    end
  end

  def pipeline_stage_condition(stage_id)
    { 'attribute_key' => 'pipeline_stage_id', 'filter_operator' => 'equal_to', 'values' => [stage_id], 'query_operator' => nil }
  end

  describe 'conversation_updated' do
    let!(:automation_rule) { create(:automation_rule, event_name: 'conversation_updated', account: account) }
    let(:event) do
      Events::Base.new('conversation_updated', Time.zone.now, { conversation: conversation,
                                                                changed_attributes: { status: %w[Resolved Open] } })
    end

    context 'when matching rules are present' do
      it 'calls AutomationRules::ActionService if conditions match' do
        allow(condition_match).to receive(:present?).and_return(true)
        listener.conversation_updated(event)
        expect(AutomationRules::ActionService).to have_received(:new).with(automation_rule, account, conversation)
      end

      it 'does not call AutomationRules::ActionService if conditions do not match' do
        allow(condition_match).to receive(:present?).and_return(false)
        listener.conversation_updated(event)
        expect(AutomationRules::ActionService).not_to have_received(:new).with(automation_rule, account, conversation)
      end

      it 'calls AutomationRules::ActionService for each rule when multiple rules are present' do
        create(:automation_rule, event_name: 'conversation_updated', account: account)
        allow(condition_match).to receive(:present?).and_return(true)
        listener.conversation_updated(event)
        expect(AutomationRules::ActionService).to have_received(:new).twice
      end

      it 'does not call AutomationRules::ActionService if performed by automation' do
        event.data[:performed_by] = automation_rule
        allow(condition_match).to receive(:present?).and_return(true)
        listener.conversation_updated(event)
        expect(AutomationRules::ActionService).not_to have_received(:new).with(automation_rule, account, conversation)
      end
    end
  end

  describe 'conversation_opened' do
    let!(:automation_rule) { create(:automation_rule, event_name: 'conversation_opened', account: account) }
    let(:event) do
      Events::Base.new('conversation_opened', Time.zone.now, { conversation: conversation,
                                                               changed_attributes: { status: %w[Resolved Open] } })
    end

    context 'when matching rules are present' do
      it 'calls AutomationRules::ActionService if conditions match' do
        allow(condition_match).to receive(:present?).and_return(true)
        listener.conversation_opened(event)
        expect(AutomationRules::ActionService).to have_received(:new).with(automation_rule, account, conversation)
      end

      it 'does not call AutomationRules::ActionService if conditions do not match' do
        allow(condition_match).to receive(:present?).and_return(false)
        listener.conversation_opened(event)
        expect(AutomationRules::ActionService).not_to have_received(:new).with(automation_rule, account, conversation)
      end

      it 'calls AutomationRules::ActionService for each rule when multiple rules are present' do
        create(:automation_rule, event_name: 'conversation_opened', account: account)
        allow(condition_match).to receive(:present?).and_return(true)
        listener.conversation_opened(event)
        expect(AutomationRules::ActionService).to have_received(:new).twice
      end

      it 'does not call AutomationRules::ActionService if performed by automation' do
        event.data[:performed_by] = automation_rule
        allow(condition_match).to receive(:present?).and_return(true)
        listener.conversation_opened(event)
        expect(AutomationRules::ActionService).not_to have_received(:new).with(automation_rule, account, conversation)
      end
    end
  end

  describe 'conversation_resolved' do
    let!(:automation_rule) { create(:automation_rule, event_name: 'conversation_resolved', account: account) }
    let(:event) do
      Events::Base.new('conversation_resolved', Time.zone.now, { conversation: conversation,
                                                                 changed_attributes: { status: %w[Snoozed Open] } })
    end

    context 'when matching rules are present' do
      it 'calls AutomationRules::ActionService if conditions match' do
        allow(condition_match).to receive(:present?).and_return(true)
        listener.conversation_resolved(event)
        expect(AutomationRules::ActionService).to have_received(:new).with(automation_rule, account, conversation)
      end

      it 'does not call AutomationRules::ActionService if conditions do not match' do
        allow(condition_match).to receive(:present?).and_return(false)
        listener.conversation_resolved(event)
        expect(AutomationRules::ActionService).not_to have_received(:new).with(automation_rule, account, conversation)
      end

      it 'calls AutomationRules::ActionService for each rule when multiple rules are present' do
        create(:automation_rule, event_name: 'conversation_resolved', account: account)
        allow(condition_match).to receive(:present?).and_return(true)
        listener.conversation_resolved(event)
        expect(AutomationRules::ActionService).to have_received(:new).twice
      end

      it 'does not call AutomationRules::ActionService if performed by automation' do
        event.data[:performed_by] = automation_rule
        allow(condition_match).to receive(:present?).and_return(true)
        listener.conversation_resolved(event)
        expect(AutomationRules::ActionService).not_to have_received(:new).with(automation_rule, account, conversation)
      end
    end
  end

  describe 'message_created' do
    let!(:automation_rule) { create(:automation_rule, event_name: 'message_created', account: account) }
    let!(:message) { create(:message, account: account, conversation: conversation) }
    let(:event) do
      Events::Base.new('message_created', Time.zone.now, { message: message,
                                                           changed_attributes: { content: %w[nil Hi] } })
    end

    context 'when matching rules are present' do
      it 'calls AutomationRules::ActionService if conditions match' do
        allow(condition_match).to receive(:present?).and_return(true)
        listener.message_created(event)
        expect(AutomationRules::ActionService).to have_received(:new).with(automation_rule, account, conversation)
      end

      it 'does not call AutomationRules::ActionService if conditions do not match' do
        allow(condition_match).to receive(:present?).and_return(false)
        listener.message_created(event)
        expect(AutomationRules::ActionService).not_to have_received(:new).with(automation_rule, account, conversation)
      end

      it 'calls AutomationRules::ActionService for each rule when multiple rules are present' do
        create(:automation_rule, event_name: 'message_created', account: account)
        allow(condition_match).to receive(:present?).and_return(true)
        listener.message_created(event)
        expect(AutomationRules::ActionService).to have_received(:new).twice
      end

      it 'does not call AutomationRules::ActionService if performed by automation' do
        event.data[:performed_by] = automation_rule
        allow(condition_match).to receive(:present?).and_return(true)
        listener.message_created(event)
        expect(AutomationRules::ActionService).not_to have_received(:new).with(automation_rule, account, conversation)
      end

      it 'does not call AutomationRules::ActionService if message is activity message' do
        message.update!(message_type: 'activity')
        allow(condition_match).to receive(:present?).and_return(true)
        listener.message_created(event)
        expect(AutomationRules::ActionService).not_to have_received(:new).with(automation_rule, account, conversation)
      end

      it 'does not call AutomationRules::ActionService if message is auto reply email' do
        email_channel = create(:channel_email, account: account)
        email_inbox = create(:inbox, channel: email_channel, account: account)
        email_conversation = create(:conversation, inbox: email_inbox, account: account)
        email_message = create(:message, conversation: email_conversation, account: account, content_attributes: { email: { auto_reply: true } })
        email_event = Events::Base.new('message_created', Time.zone.now, { message: email_message })
        allow(condition_match).to receive(:present?).and_return(true)

        listener.message_created(email_event)
        expect(AutomationRules::ActionService).not_to have_received(:new)
      end

      it 'calls AutomationRules::ActionService if message is a private note' do
        message.update!(private: true)
        allow(condition_match).to receive(:present?).and_return(true)

        listener.message_created(event)

        expect(AutomationRules::ActionService).to have_received(:new).with(automation_rule, account, conversation)
      end

      it 'does not call AutomationRules::ActionService if conditions do not match based on content' do
        message.update!(processed_message_content: 'hi', content: "hi\n\nhello")
        allow(condition_match).to receive(:present?).and_return(false)
        listener.message_created(event)
        expect(AutomationRules::ActionService).not_to have_received(:new).with(automation_rule, account, conversation)
      end

      it 'passes conversation attributes to conditions filter service' do
        conversation.update!(status: :open, priority: :high)
        listener.message_created(event)
        expect(AutomationRules::ConditionsFilterService).to have_received(:new).with(
          automation_rule,
          conversation,
          { message: message, changed_attributes: { content: %w[nil Hi] } }
        )
      end
    end
  end

  describe 'delayed rules' do
    let!(:automation_rule) { create(:automation_rule, event_name: 'conversation_updated', account: account, execution_delay: 60) }
    let(:event) do
      Events::Base.new('conversation_updated', Time.zone.now, { conversation: conversation, changed_attributes: {} })
    end

    before { allow(condition_match).to receive(:present?).and_return(true) }

    context 'when the delayed_automations feature is enabled' do
      before { account.enable_features!('delayed_automations') }

      it 'records a pending execution instead of running actions' do
        expect { listener.conversation_updated(event) }.to change(AutomationRulePendingExecution, :count).by(1)
        expect(AutomationRules::ActionService).not_to have_received(:new)
        expect(AutomationRulePendingExecution.last.due_at).to be_within(5.seconds).of(60.minutes.from_now)
      end

      it 'still runs rules without a delay immediately' do
        automation_rule.update!(execution_delay: nil)

        expect { listener.conversation_updated(event) }.not_to change(AutomationRulePendingExecution, :count)
        expect(AutomationRules::ActionService).to have_received(:new).with(automation_rule, account, conversation)
      end
    end

    context 'when the delayed_automations feature is disabled' do
      it 'neither arms a pending execution nor falls back to immediate execution' do
        expect { listener.conversation_updated(event) }.not_to change(AutomationRulePendingExecution, :count)
        expect(AutomationRules::ActionService).not_to have_received(:new)
      end
    end
  end

  # The builder's "customer unresponsive" trigger writes message_type = outgoing plus
  # private_note = false. A pending status condition can be joined to those structural conditions
  # so the follow-up only arms while the conversation is pending.
  describe 'the curated customer-unresponsive trigger' do
    let(:automation_rule) do
      create(:automation_rule, account: account, event_name: 'message_created', execution_delay: 60,
                               conditions: [
                                 { 'attribute_key' => 'message_type', 'filter_operator' => 'equal_to',
                                   'values' => ['outgoing'], 'query_operator' => 'and' },
                                 { 'attribute_key' => 'private_note', 'filter_operator' => 'equal_to',
                                   'values' => [false], 'query_operator' => 'and' },
                                 { 'attribute_key' => 'inbox_id', 'filter_operator' => 'equal_to',
                                   'values' => [conversation.inbox_id], 'query_operator' => 'and' },
                                 { 'attribute_key' => 'status', 'filter_operator' => 'equal_to',
                                   'values' => ['pending'], 'query_operator' => nil }
                               ],
                               actions: [{ 'action_name' => 'add_label', 'action_params' => ['stale'] }])
    end

    before do
      allow(AutomationRules::ConditionsFilterService).to receive(:new).and_call_original
      account.enable_features!('delayed_automations')
      automation_rule
    end

    it 'arms the wait on a real agent reply' do
      conversation.pending!
      reply = create(:message, account: account, conversation: conversation, message_type: :outgoing)
      event = Events::Base.new('message_created', Time.zone.now, { message: reply })

      expect { listener.message_created(event) }.to change(AutomationRulePendingExecution, :count).by(1)
      expect(AutomationRulePendingExecution.last.automation_rule).to eq(automation_rule)
    end

    it 'does not arm the wait on a private note' do
      conversation.pending!
      note = create(:message, account: account, conversation: conversation, message_type: :outgoing, private: true)
      event = Events::Base.new('message_created', Time.zone.now, { message: note })

      expect { listener.message_created(event) }.not_to change(AutomationRulePendingExecution, :count)
    end

    it 'does not arm the wait when the conversation is not pending' do
      conversation.open!
      reply = create(:message, account: account, conversation: conversation, message_type: :outgoing)
      event = Events::Base.new('message_created', Time.zone.now, { message: reply })

      expect { listener.message_created(event) }.not_to change(AutomationRulePendingExecution, :count)
    end
  end

  describe 'message_edited' do
    let!(:edited_rule) { create(:automation_rule, event_name: 'message_edited', account: account) }
    let!(:created_rule) { create(:automation_rule, event_name: 'message_created', account: account) }
    let!(:message) { create(:message, account: account, conversation: conversation) }
    let(:event) { Events::Base.new('message_edited', Time.zone.now, { message: message }) }

    before { allow(condition_match).to receive(:present?).and_return(true) }

    it 'runs only the rules whose trigger is message_edited' do
      listener.message_edited(event)

      expect(AutomationRules::ActionService).to have_received(:new).with(edited_rule, account, conversation).once
      expect(AutomationRules::ActionService).not_to have_received(:new).with(created_rule, account, conversation)
    end

    it 'evaluates the conditions against the edited message' do
      listener.message_edited(event)

      expect(AutomationRules::ConditionsFilterService).to have_received(:new).with(edited_rule, conversation,
                                                                                   { message: message, changed_attributes: nil })
    end

    it 'does not run the rule when the conditions do not match' do
      allow(condition_match).to receive(:present?).and_return(false)

      listener.message_edited(event)

      expect(AutomationRules::ActionService).not_to have_received(:new)
    end

    it 'does not run the rule when the edit was performed by an automation' do
      event.data[:performed_by] = edited_rule

      listener.message_edited(event)

      expect(AutomationRules::ActionService).not_to have_received(:new)
    end
  end
end
