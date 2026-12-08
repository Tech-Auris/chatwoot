require 'rails_helper'

describe ActionService do
  let(:account) { create(:account) }

  describe '#resolve_conversation' do
    let(:conversation) { create(:conversation) }
    let(:action_service) { described_class.new(conversation) }

    it 'resolves the conversation' do
      expect(conversation.status).to eq('open')
      action_service.resolve_conversation(nil)
      expect(conversation.reload.status).to eq('resolved')
    end
  end

  describe '#open_conversation' do
    let(:conversation) { create(:conversation, status: :resolved) }
    let(:action_service) { described_class.new(conversation) }

    it 'opens the conversation' do
      expect(conversation.status).to eq('resolved')
      action_service.open_conversation(nil)
      expect(conversation.reload.status).to eq('open')
    end
  end

  describe '#change_priority' do
    let(:conversation) { create(:conversation) }
    let(:action_service) { described_class.new(conversation) }

    it 'changes the priority of the conversation to medium' do
      action_service.change_priority(['medium'])
      expect(conversation.reload.priority).to eq('medium')
    end

    it 'changes the priority of the conversation to nil' do
      action_service.change_priority(['nil'])
      expect(conversation.reload.priority).to be_nil
    end
  end

  describe '#move_to_funnel_stage' do
    let(:conversation) { create(:conversation, account: account) }
    let(:action_service) { described_class.new(conversation) }
    let(:scheduled) { create(:funnel_stage, name: "scheduled_#{SecureRandom.hex(4)}") }

    it 'moves the conversation and records the move as made by automation' do
      action_service.move_to_funnel_stage([scheduled.id])

      expect(conversation.reload.funnel_stage_id).to eq(scheduled.id)
      change = account.funnel_stage_changes.last
      expect(change).to have_attributes(new_stage: scheduled.name, source: 'automation', user_id: nil)
    end

    it 'does nothing when the conversation is already on that stage' do
      conversation.update!(funnel_stage_id: scheduled.id)

      expect { action_service.move_to_funnel_stage([scheduled.id]) }.not_to change(FunnelStageChange, :count)
    end

    it 'moves to the lost stage with the loss reason given as the second value' do
      lost = create(:funnel_stage, name: "lost_#{SecureRandom.hex(4)}", requires_loss_reason: true)
      reason = create(:loss_reason)

      action_service.move_to_funnel_stage([lost.id, reason.id])

      expect(conversation.reload).to have_attributes(funnel_stage_id: lost.id, loss_reason_id: reason.id)
    end
  end

  describe '#assign_origem' do
    let(:contact) { create(:contact, account: account) }
    let(:conversation) { create(:conversation, account: account, contact: contact) }
    let(:action_service) { described_class.new(conversation) }

    it 'writes the given origem to the conversation column' do
      action_service.assign_origem(['Facebook'])
      expect(conversation.reload.origem).to eq('Facebook')
    end

    # Operator-triggered rules are allowed to override the auto-attribution,
    # so an existing value gets replaced when the rule fires.
    it 'overwrites an existing origem on the conversation' do
      conversation.update!(origem: 'Instagram')
      action_service.assign_origem(['Google'])
      expect(conversation.reload.origem).to eq('Google')
    end

    it 'clears the origem when passed nil sentinel' do
      conversation.update!(origem: 'Facebook')
      action_service.assign_origem(['nil'])
      expect(conversation.reload.origem).to be_nil
    end
  end

  describe '#enable_ai / #disable_ai' do
    let(:conversation) { create(:conversation, account: account) }
    let(:action_service) { described_class.new(conversation) }

    context 'when account is in attribute mode' do
      before { account.update!(ai_status_uses_attribute: true) }

      it 'flips ai_enabled to false' do
        expect(conversation.ai_enabled).to be true

        action_service.disable_ai(nil)

        expect(conversation.reload.ai_enabled).to be false
      end

      it 'flips ai_enabled back to true' do
        conversation.update!(ai_enabled: false)

        action_service.enable_ai(nil)

        expect(conversation.reload.ai_enabled).to be true
      end
    end

    context 'when account is in legacy label mode' do
      it 'adds the agente-off label on disable and removes it on enable' do
        action_service.disable_ai(nil)
        expect(conversation.reload.label_list).to include('agente-off')

        action_service.enable_ai(nil)
        expect(conversation.reload.label_list).not_to include('agente-off')
      end

      it 'does not touch the ai_enabled column in legacy mode' do
        action_service.disable_ai(nil)
        expect(conversation.reload.ai_enabled).to be true
      end
    end
  end

  describe '#assign_agent' do
    let(:agent) { create(:user, account: account, role: :agent) }
    let(:inbox_member) { create(:inbox_member, inbox: conversation.inbox, user: agent) }
    let(:conversation) { create(:conversation, :with_assignee, account: account) }
    let(:action_service) { described_class.new(conversation) }

    it 'unassigns the conversation if agent id is nil' do
      action_service.assign_agent(['nil'])
      expect(conversation.reload.assignee).to be_nil
    end

    context 'when agent is confirmed' do
      it 'assigns the agent to the conversation' do
        inbox_member
        action_service.assign_agent([agent.id])
        expect(conversation.reload.assignee).to eq(agent)
      end
    end

    context 'when the agent is an administrator' do
      let(:administrator) { create(:user, account: account, role: :administrator) }

      it 'does not assign the administrator' do
        original_assignee = conversation.assignee
        action_service.assign_agent([administrator.id])
        expect(conversation.reload.assignee).to eq(original_assignee)
      end

      it 'assigns the administrator when it is the AI user' do
        InstallationConfig.where(name: 'SECRETARY_AI_USER_ID').first_or_create!(value: administrator.id.to_s, locked: false)
        GlobalConfig.clear_cache
        action_service.assign_agent([administrator.id])
        expect(conversation.reload.assignee).to eq(administrator)
      end
    end

    context 'when the agent is a manager outside the inbox' do
      it 'assigns the manager' do
        manager = create(:user, account: account, role: :manager)
        action_service.assign_agent([manager.id])
        expect(conversation.reload.assignee).to eq(manager)
      end
    end

    context 'when agent is unconfirmed' do
      let(:unconfirmed_agent) { create(:user, account: account, role: :agent, skip_confirmation: false) }
      let(:unconfirmed_inbox_member) { create(:inbox_member, inbox: conversation.inbox, user: unconfirmed_agent) }

      it 'does not assign unconfirmed agent to the conversation' do
        unconfirmed_inbox_member
        original_assignee = conversation.assignee
        action_service.assign_agent([unconfirmed_agent.id])
        expect(conversation.reload.assignee).to eq(original_assignee)
      end
    end

    context 'when assigning the last responding agent' do
      it 'assigns the last agent who replied publicly' do
        note_author = create(:user, account: account, role: :agent)
        inbox_member
        create(:inbox_member, inbox: conversation.inbox, user: note_author)
        create(:message, message_type: :outgoing, account: account,
                         inbox: conversation.inbox, conversation: conversation, sender: agent)
        create(:message, message_type: :outgoing, private: true, account: account,
                         inbox: conversation.inbox, conversation: conversation, sender: note_author)

        action_service.assign_agent(['last_responding_agent'])

        expect(conversation.reload.assignee).to eq(agent)
      end

      it 'does not assign the conversation when there is no public agent reply' do
        inbox_member
        original_assignee = conversation.assignee
        create(:message, message_type: :outgoing, private: true, account: account,
                         inbox: conversation.inbox, conversation: conversation, sender: agent)

        action_service.assign_agent(['last_responding_agent'])

        expect(conversation.reload.assignee).to eq(original_assignee)
      end
    end
  end

  describe '#assign_team' do
    let(:agent) { create(:user, account: account, role: :agent) }
    let(:inbox_member) { create(:inbox_member, inbox: conversation.inbox, user: agent) }
    let(:team) { create(:team, name: 'ConversationTeam', account: account) }
    let(:conversation) { create(:conversation, :with_team, account: account) }
    let(:action_service) { described_class.new(conversation) }

    context 'when team_id is not present' do
      it 'unassign the if team_id is "nil"' do
        expect do
          action_service.assign_team(['nil'])
        end.not_to raise_error
        expect(conversation.reload.team).to be_nil
      end

      it 'unassign the if team_id is 0' do
        expect do
          action_service.assign_team([0])
        end.not_to raise_error
        expect(conversation.reload.team).to be_nil
      end
    end

    context 'when team_id is present' do
      it 'assign the team if the team is part of the account' do
        original_team = conversation.team
        expect do
          action_service.assign_team([team.id])
        end.to change { conversation.reload.team }.from(original_team)
      end

      it 'does not assign the team if the team is part of the account' do
        original_team = conversation.team
        invalid_team_id = 999_999_999
        expect do
          action_service.assign_team([invalid_team_id])
        end.not_to change { conversation.reload.team }.from(original_team)
      end
    end
  end

  describe '#remove_assigned_agent' do
    let(:conversation) { create(:conversation, :with_assignee, account: account) }
    let(:action_service) { described_class.new(conversation) }

    it 'unassigns the conversation' do
      expect(conversation.reload.assignee).to be_present
      action_service.remove_assigned_agent(nil)
      expect(conversation.reload.assignee).to be_nil
    end
  end

  describe '#create_scheduled_message' do
    it 'creates scheduled message with content and delay' do
      conversation = create(:conversation, account: account)
      user = create(:user, account: account)
      Current.user = user
      action_service = described_class.new(conversation)

      action_service.create_scheduled_message([{ content: 'Hello', delay_minutes: 10 }])

      scheduled_message = conversation.scheduled_messages.last

      expect(scheduled_message.content).to eq('Hello')
      expect(scheduled_message.status).to eq('pending')
      expect(scheduled_message.scheduled_at).to be_within(1.minute).of(10.minutes.from_now)
    end

    it 'attaches blob when blob_id is provided' do
      conversation = create(:conversation, account: account)
      user = create(:user, account: account)
      Current.user = user
      action_service = described_class.new(conversation)
      blob = ActiveStorage::Blob.create_and_upload!(io: Rails.root.join('spec/assets/avatar.png').open, filename: 'avatar.png')

      action_service.create_scheduled_message([{ content: 'With attachment', delay_minutes: 5, blob_id: blob.id }])

      expect(conversation.scheduled_messages.last.attachment).to be_attached
    end

    it 'skips a marketing message for a contact who opted out of marketing' do
      conversation = create(:conversation, account: account)
      conversation.contact.update!(marketing_opt_out: true)

      described_class.new(conversation).create_scheduled_message([{ content: 'Hora da limpeza', delay_minutes: 10, marketing: true }])

      expect(conversation.scheduled_messages).to be_empty
    end

    it 'schedules a marketing message for a contact who did not opt out, marked as marketing' do
      conversation = create(:conversation, account: account)

      described_class.new(conversation).create_scheduled_message([{ content: 'Hora da limpeza', delay_minutes: 10, marketing: true }])

      expect(conversation.scheduled_messages.sole.marketing).to be(true)
    end

    it 'moves a marketing message a flow schedules off-hours to the next opening' do
      zone = ActiveSupport::TimeZone['America/Sao_Paulo']
      conversation = create(:conversation, account: account)
      Current.executed_by = create(:flow, account: account)

      travel_to(zone.parse('2027-06-05 13:00')) do
        described_class.new(conversation).create_scheduled_message([{ content: 'Oi', delay_minutes: 10, marketing: true }])
      end

      expect(conversation.scheduled_messages.sole.scheduled_at).to eq(zone.parse('2027-06-07 08:00'))
    ensure
      Current.reset
    end

    it 'keeps the delay of a marketing message scheduled by hand' do
      zone = ActiveSupport::TimeZone['America/Sao_Paulo']
      conversation = create(:conversation, account: account)
      Current.user = create(:user, account: account)

      travel_to(zone.parse('2027-06-05 13:00')) do
        described_class.new(conversation).create_scheduled_message([{ content: 'Oi', delay_minutes: 10, marketing: true }])
      end

      expect(conversation.scheduled_messages.sole.scheduled_at).to eq(zone.parse('2027-06-05 13:10'))
    end

    it 'does not watch a stage outside an automation' do
      conversation = create(:conversation, account: account)

      described_class.new(conversation).create_scheduled_message([{ content: 'Oi', delay_minutes: 10, cancel_on_stage_exit: true }])

      expect(conversation.scheduled_messages.sole.watched_stage).to be_nil
    end

    it 'saves hold_on_reply when the option is on and leaves it off by default' do
      conversation = create(:conversation, account: account)
      service = described_class.new(conversation)

      service.create_scheduled_message([{ content: 'Retém', delay_minutes: 10, hold_on_reply: true }])
      service.create_scheduled_message([{ content: 'Não retém', delay_minutes: 10 }])

      expect(conversation.scheduled_messages.order(:id).pluck(:hold_on_reply)).to eq([true, false])
    end

    it 'schedules a message that is not marketing even for a contact who opted out' do
      conversation = create(:conversation, account: account)
      conversation.contact.update!(marketing_opt_out: true)

      described_class.new(conversation).create_scheduled_message([{ content: 'Lembrete', delay_minutes: 10 }])

      expect(conversation.scheduled_messages.sole.marketing).to be(false)
    end
  end

  # Fase 2 · PR B: the `trigger_conversion_event` automation action fans out
  # to the marketing trigger service with explicit conversion_event ids.
  describe '#trigger_conversion_event' do
    let(:conversation) { create(:conversation, account: account) }
    let(:action_service) { described_class.new(conversation) }

    it 'delegates to Marketing::TriggerConversionEventsService with the ids and automation_action trigger' do
      trigger = instance_double(Marketing::TriggerConversionEventsService, perform: nil)
      allow(Marketing::TriggerConversionEventsService).to receive(:new).and_return(trigger)

      action_service.trigger_conversion_event([42, 99])

      expect(Marketing::TriggerConversionEventsService).to have_received(:new).with(
        conversation: conversation,
        trigger_type: 'automation_action',
        explicit_event_ids: [42, 99]
      )
      expect(trigger).to have_received(:perform)
    end

    it 'is a no-op when the ids array is empty' do
      allow(Marketing::TriggerConversionEventsService).to receive(:new)

      action_service.trigger_conversion_event([])

      expect(Marketing::TriggerConversionEventsService).not_to have_received(:new)
    end

    # Automation values arrive as strings from the form; ints and zero-padding
    # both need to survive the cast.
    it 'coerces string ids to integers and drops zeros' do
      trigger = instance_double(Marketing::TriggerConversionEventsService, perform: nil)
      allow(Marketing::TriggerConversionEventsService).to receive(:new).and_return(trigger)

      action_service.trigger_conversion_event(['7', '0', 'not-a-number'])

      expect(Marketing::TriggerConversionEventsService).to have_received(:new).with(
        hash_including(explicit_event_ids: [7])
      )
    end
  end
end
