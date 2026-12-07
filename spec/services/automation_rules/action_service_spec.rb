require 'rails_helper'

RSpec.describe AutomationRules::ActionService do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account) }
  let(:conversation) { create(:conversation, account: account) }
  let!(:rule) do
    create(:automation_rule, account: account,
                             actions: [
                               { action_name: 'send_webhook_event', action_params: ['https://example.com'] },
                               { action_name: 'send_message', action_params: { message: 'Hello' } }
                             ])
  end

  describe '#perform' do
    context 'when actions are defined in the rule' do
      it 'will call the actions' do
        expect(Messages::MessageBuilder).to receive(:new)
        expect(WebhookJob).to receive(:perform_later)
        described_class.new(rule, account, conversation).perform
      end

      it 'signs the webhook with the automation webhook secret' do
        expect(WebhookJob).to receive(:perform_later)
          .with('https://example.com', hash_including(event: "automation_event.#{rule.event_name}"), secret: AutomationRules::WebhookSecret.value)
        described_class.new(rule, account, conversation).perform
      end
    end

    context 'when the account is configured to pt_BR' do
      let(:pt_account) { create(:account, locale: 'pt_BR') }
      let(:pt_conversation) { create(:conversation, account: pt_account, ai_enabled: true) }
      let(:pt_rule) do
        create(:automation_rule, account: pt_account,
                                 actions: [{ action_name: 'disable_ai', action_params: [] }])
      end

      before { pt_account.update!(ai_status_uses_attribute: true) }

      it 'renders activity messages in the account language even outside a controller' do
        # Listener runs in a Sidekiq job, where I18n.locale falls back to :en.
        # Simulate that and assert the wrapper still produces pt_BR copy.
        I18n.with_locale(:en) do
          perform_enqueued_jobs do
            described_class.new(pt_rule, pt_account, pt_conversation).perform
          end
        end

        activity = pt_conversation.messages.where(message_type: :activity).last
        expect(activity.content).to eq(I18n.t('conversations.activity.ai_status.disabled_system', locale: :pt_BR))
      end
    end

    describe '#perform with send_attachment action' do
      let(:message_builder) { double }

      before do
        allow(Messages::MessageBuilder).to receive(:new).and_return(message_builder)
        rule.actions.delete_if { |a| a['action_name'] == 'send_message' }
        rule.files.attach(io: Rails.root.join('spec/assets/avatar.png').open, filename: 'avatar.png', content_type: 'image/png')
        rule.save!
        rule.actions << { action_name: 'send_attachment', action_params: [rule.files.first.blob_id] }
      end

      it 'will send attachment' do
        expect(message_builder).to receive(:perform)
        described_class.new(rule, account, conversation).perform
      end

      it 'will not send attachment is conversation is a tweet' do
        twitter_inbox = create(:inbox, channel: create(:channel_twitter_profile, account: account))
        conversation = create(:conversation, inbox: twitter_inbox, additional_attributes: { type: 'tweet' })
        expect(message_builder).not_to receive(:perform)
        described_class.new(rule, account, conversation).perform
      end
    end

    describe '#perform with send_webhook_event action' do
      it 'will send webhook event' do
        expect(rule.actions.pluck('action_name')).to include('send_webhook_event')
        expect(WebhookJob).to receive(:perform_later)
        described_class.new(rule, account, conversation).perform
      end

      it 'signs the webhook with the automation webhook secret' do
        expect(WebhookJob).to receive(:perform_later)
          .with('https://example.com', hash_including(event: "automation_event.#{rule.event_name}"), secret: AutomationRules::WebhookSecret.value)
        described_class.new(rule, account, conversation).perform
      end
    end

    describe '#perform with send_message action' do
      let(:message_builder) { double }

      before do
        allow(Messages::MessageBuilder).to receive(:new).and_return(message_builder)
      end

      it 'will send message' do
        expect(rule.actions.pluck('action_name')).to include('send_message')
        expect(message_builder).to receive(:perform)
        described_class.new(rule, account, conversation).perform
      end

      it 'will not send message if conversation is a tweet' do
        expect(rule.actions.pluck('action_name')).to include('send_message')
        twitter_inbox = create(:inbox, channel: create(:channel_twitter_profile, account: account))
        conversation = create(:conversation, inbox: twitter_inbox, additional_attributes: { type: 'tweet' })
        expect(message_builder).not_to receive(:perform)
        described_class.new(rule, account, conversation).perform
      end
    end

    describe '#perform with send_message action marked as marketing' do
      before { rule.update!(actions: [{ action_name: 'send_message', action_params: ['Promoção', nil, { marketing: true }] }]) }

      it 'does not send it to a contact who opted out of marketing' do
        conversation.contact.update!(marketing_opt_out: true)

        expect { described_class.new(rule, account, conversation).perform }.not_to(change { conversation.messages.outgoing.count })
      end

      it 'sends it to a contact who did not opt out' do
        expect { described_class.new(rule, account, conversation).perform }.to change { conversation.messages.outgoing.count }.by(1)
      end

      it 'sends a message that is not marketing to a contact who opted out' do
        conversation.contact.update!(marketing_opt_out: true)
        rule.update!(actions: [{ action_name: 'send_message', action_params: ['Lembrete'] }])

        expect { described_class.new(rule, account, conversation).perform }.to change { conversation.messages.outgoing.count }.by(1)
      end
    end

    describe '#perform with send_message action and a template fallback' do
      let(:template_params) { { 'name' => 'no_show', 'language' => 'pt_BR', 'processed_params' => { 'body' => { '1' => '{{contact.name}}' } } } }
      let(:provider) { 'whatsapp_cloud' }
      let(:channel) do
        create(:channel_whatsapp, account: account, provider: provider, sync_templates: false, validate_provider_config: false)
      end
      let(:conversation) { create(:conversation, account: account, inbox: channel.inbox) }
      let(:window_open) { false }
      let(:action_params) { ['Oi, sentimos sua falta', template_params] }
      let(:sent_message) { conversation.messages.outgoing.last }

      before do
        rule.update!(actions: [{ action_name: 'send_message', action_params: action_params }])
        allow(conversation).to receive(:can_reply?).and_return(window_open)
        described_class.new(rule, account, conversation).perform
      end

      it 'sends the template when the 24h window is closed' do
        expect(sent_message.content).to eq('Oi, sentimos sua falta')
        expect(sent_message.additional_attributes['template_params']).to include('name' => 'no_show')
      end

      context 'when the 24h window is open' do
        let(:window_open) { true }

        it 'sends only the text' do
          expect(sent_message.content).to eq('Oi, sentimos sua falta')
          expect(sent_message.additional_attributes['template_params']).to be_nil
        end
      end

      context 'when the inbox is Baileys' do
        let(:provider) { 'baileys' }

        it 'sends only the text' do
          expect(sent_message.additional_attributes['template_params']).to be_nil
        end
      end

      context 'when the rule only has the text' do
        let(:action_params) { ['Oi, sentimos sua falta'] }

        it 'sends the text as before' do
          expect(sent_message.content).to eq('Oi, sentimos sua falta')
          expect(sent_message.additional_attributes['template_params']).to be_nil
        end
      end
    end

    describe '#perform with send_email_to_team action' do
      let!(:team) { create(:team, account: account) }

      before do
        rule.actions << { action_name: 'send_email_to_team', action_params: [{ team_ids: [team.id], message: 'Hello' }] }
      end

      it 'will send email to team' do
        expect(TeamNotifications::AutomationNotificationMailer).to receive(:conversation_creation).with(conversation, team, 'Hello').and_call_original
        described_class.new(rule, account, conversation).perform
      end

      it 'never emails a team of another account' do
        foreign = create(:team, account: create(:account))
        rule.actions = [{ action_name: 'send_email_to_team', action_params: [{ team_ids: [foreign.id], message: 'Hello' }] }]

        expect(TeamNotifications::AutomationNotificationMailer).not_to receive(:conversation_creation)
        described_class.new(rule, account, conversation).perform
      end
    end

    describe '#perform with remove assignment actions' do
      let!(:team) { create(:team, account: account) }

      before do
        conversation.update!(assignee: agent, team: team)
        rule.actions = [
          { action_name: 'remove_assigned_agent', action_params: [] },
          { action_name: 'remove_assigned_team', action_params: [] }
        ]
        rule.save!
      end

      it 'removes assignee and team from the conversation' do
        described_class.new(rule, account, conversation).perform

        expect(conversation.reload.assignee).to be_nil
        expect(conversation.team).to be_nil
      end
    end

    describe '#perform with remove_custom_attribute action' do
      before do
        conversation.update!(custom_attributes: { 'fechamento' => 'Em negociação', 'origem' => 'tráfego pago' })
        rule.actions = [{ action_name: 'remove_custom_attribute', action_params: ['fechamento'] }]
        rule.save!
      end

      # Writing an empty value instead would leave the key behind, and on a list attribute that reads
      # as unset on screen while hiding the control an agent would use to clear it.
      it 'drops the key instead of emptying it, and leaves the other attributes alone' do
        described_class.new(rule, account, conversation).perform

        expect(conversation.reload.custom_attributes).to eq({ 'origem' => 'tráfego pago' })
      end

      it 'does not touch the conversation when the attribute was never set' do
        rule.update!(actions: [{ action_name: 'remove_custom_attribute', action_params: ['inexistente'] }])

        expect { described_class.new(rule, account, conversation).perform }.not_to(change { conversation.reload.updated_at })
      end
    end

    describe '#perform with send_email_transcript action' do
      before do
        allow(account).to receive(:email_transcript_enabled?).and_return(true)
        allow(account).to receive(:within_email_rate_limit?).and_return(true)
        allow(account).to receive(:increment_email_sent_count).and_return(true)
        rule.actions << { action_name: 'send_email_transcript', action_params: ['contact@example.com, agent@example.com,agent1@example.com'] }
        rule.save!
      end

      it 'will send email to transcript to action params emails' do
        mailer = double
        allow(ConversationReplyMailer).to receive(:with).and_return(mailer)
        allow(mailer).to receive(:conversation_transcript).with(conversation, 'contact@example.com')
        allow(mailer).to receive(:conversation_transcript).with(conversation, 'agent@example.com')
        allow(mailer).to receive(:conversation_transcript).with(conversation, 'agent1@example.com')

        described_class.new(rule, account, conversation).perform
        expect(mailer).to have_received(:conversation_transcript).exactly(3).times
      end

      it 'will send email to transcript to contacts' do
        rule.actions = [{ action_name: 'send_email_transcript', action_params: ['{{contact.email}}'] }]
        rule.save!

        mailer = double
        allow(ConversationReplyMailer).to receive(:with).and_return(mailer)
        allow(mailer).to receive(:conversation_transcript).with(conversation, conversation.contact.email)

        described_class.new(rule.reload, account, conversation).perform
        expect(mailer).to have_received(:conversation_transcript).exactly(1).times
      end
    end

    describe '#perform with add_label action' do
      before do
        rule.actions << { action_name: 'add_label', action_params: %w[bug feature] }
        rule.save!
      end

      it 'will add labels to conversation' do
        described_class.new(rule, account, conversation).perform
        expect(conversation.reload.label_list).to include('bug', 'feature')
      end

      it 'will not duplicate existing labels' do
        conversation.add_labels(['bug'])
        described_class.new(rule, account, conversation).perform
        expect(conversation.reload.label_list.count('bug')).to eq(1)
        expect(conversation.reload.label_list).to include('feature')
      end
    end

    describe '#perform with remove_label action' do
      before do
        conversation.add_labels(%w[bug feature support])
        rule.actions << { action_name: 'remove_label', action_params: %w[bug feature] }
        rule.save!
      end

      it 'will remove specified labels from conversation' do
        described_class.new(rule, account, conversation).perform
        expect(conversation.reload.label_list).not_to include('bug', 'feature')
        expect(conversation.reload.label_list).to include('support')
      end

      it 'will not fail if labels do not exist on conversation' do
        conversation.update_labels(['support']) # Remove bug and feature first
        expect { described_class.new(rule, account, conversation).perform }.not_to raise_error
        expect(conversation.reload.label_list).to include('support')
      end
    end

    describe '#perform with add_private_note action' do
      let(:message_builder) { double }

      before do
        allow(Messages::MessageBuilder).to receive(:new).and_return(message_builder)
        rule.actions.delete_if { |a| a['action_name'] == 'send_message' }
        rule.actions << { action_name: 'add_private_note', action_params: ['Note'] }
      end

      it 'will add private note' do
        expect(message_builder).to receive(:perform)
        described_class.new(rule, account, conversation).perform
      end

      it 'will not add note if conversation is a tweet' do
        twitter_inbox = create(:inbox, channel: create(:channel_twitter_profile, account: account))
        conversation = create(:conversation, inbox: twitter_inbox, additional_attributes: { type: 'tweet' })
        expect(message_builder).not_to receive(:perform)
        described_class.new(rule, account, conversation).perform
      end
    end

    describe '#perform with assign_agent action' do
      before do
        create(:inbox_member, inbox: conversation.inbox, user: agent)
        rule.actions << { action_name: 'assign_agent', action_params: ['last_responding_agent'] }
      end

      it 'assigns the conversation to the last responding agent' do
        create(:message, message_type: :outgoing, account: account,
                         inbox: conversation.inbox, conversation: conversation, sender: agent)

        described_class.new(rule, account, conversation).perform

        expect(conversation.reload.assignee).to eq(agent)
      end
    end

    describe '#perform with create_scheduled_message action' do
      it 'creates scheduled message with attachment from rule files' do
        rule.files.attach(io: Rails.root.join('spec/assets/avatar.png').open, filename: 'avatar.png', content_type: 'image/png')
        rule.save!
        rule.actions = [{ action_name: 'create_scheduled_message',
                          action_params: [{ content: 'Scheduled', delay_minutes: 5, blob_id: rule.files.first.blob_id }] }]

        expect { described_class.new(rule, account, conversation).perform }
          .to change { conversation.scheduled_messages.count }.by(1)

        scheduled_message = conversation.scheduled_messages.last
        expect(scheduled_message.content).to eq('Scheduled')
        expect(scheduled_message.author).to eq(rule)
        expect(scheduled_message.attachment).to be_attached
      end

      context 'with a post-sale message (marketing) whose delay ends off-hours' do
        let(:zone) { ActiveSupport::TimeZone['America/Sao_Paulo'] }

        def schedule(marketing:)
          rule.actions = [{ action_name: 'create_scheduled_message',
                            action_params: [{ content: 'Como foi o tratamento?', delay_minutes: 10, marketing: marketing }] }]
          travel_to(zone.parse('2027-06-03 23:10')) { described_class.new(rule, account, conversation).perform }
          conversation.scheduled_messages.last
        end

        it 'schedules it for the next opening' do
          expect(schedule(marketing: true).scheduled_at).to eq(zone.parse('2027-06-04 08:00'))
        end

        it 'keeps the delay of a message that is not marketing' do
          expect(schedule(marketing: false).scheduled_at).to eq(zone.parse('2027-06-03 23:20'))
        end
      end
    end
  end
end
