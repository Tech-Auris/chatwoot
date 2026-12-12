require 'rails_helper'

RSpec.describe ScheduledMessages::SendScheduledMessageJob, type: :job do
  let(:account) { create(:account) }
  let(:author) { create(:user, account: account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let!(:scheduled_message) { create(:scheduled_message, account: account, inbox: inbox, conversation: conversation, author: author) }

  describe '#perform' do
    it 'creates message with metadata and marks as sent' do
      travel_to(3.minutes.from_now) do
        described_class.new.perform(scheduled_message.id)

        message = conversation.messages.last
        expect(message.content).to eq(scheduled_message.content)
        expect(message.additional_attributes['scheduled_message_id']).to eq(scheduled_message.id)
        expect(message.additional_attributes['scheduled_by']).to include('id' => author.id, 'type' => 'User')
        expect(scheduled_message.reload.status).to eq('sent')
      end
    end

    it 'sets automation_rule_id when author is AutomationRule' do
      automation_rule = create(:automation_rule, account: account)
      scheduled_message = create(:scheduled_message, account: account, inbox: inbox, conversation: conversation, author: automation_rule)

      travel_to(3.minutes.from_now) do
        described_class.new.perform(scheduled_message.id)

        message = conversation.messages.last
        expect(message.content_attributes['automation_rule_id']).to eq(automation_rule.id)
        expect(message.additional_attributes['scheduled_by']).to include('id' => automation_rule.id, 'type' => 'AutomationRule')
      end
    end

    it 'includes template_params when present' do
      template_params = { 'name' => 'sample_template', 'language' => 'en' }
      scheduled_message = create(:scheduled_message, account: account, inbox: inbox, conversation: conversation, author: author, content: nil,
                                                     template_params: template_params)

      travel_to(3.minutes.from_now) do
        described_class.new.perform(scheduled_message.id)

        expect(conversation.messages.last.additional_attributes['template_params']).to eq(template_params)
      end
    end

    context 'when an automation scheduled a template fallback' do
      let(:channel) do
        create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', sync_templates: false, validate_provider_config: false)
      end
      let(:inbox) { channel.inbox }
      let(:automation_rule) { create(:automation_rule, account: account) }
      let(:template_params) { { 'name' => 'no_show', 'language' => 'pt_BR' } }
      let!(:automation_message) do
        create(:scheduled_message, account: account, inbox: inbox, conversation: conversation, author: automation_rule,
                                   content: 'Oi, sentimos sua falta', template_params: template_params)
      end

      def send_with_window(open)
        allow_any_instance_of(Conversation).to receive(:can_reply?).and_return(open) # rubocop:disable RSpec/AnyInstance
        travel_to(3.minutes.from_now) { described_class.new.perform(automation_message.id) }
        conversation.messages.outgoing.last
      end

      it 'sends the text when the 24h window is open' do
        message = send_with_window(true)

        expect(message.content).to eq('Oi, sentimos sua falta')
        expect(message.additional_attributes['template_params']).to be_nil
      end

      it 'sends the template when the 24h window is closed' do
        expect(send_with_window(false).additional_attributes['template_params']).to eq(template_params)
      end

      it 'keeps sending the template a user picked by hand' do
        manual = create(:scheduled_message, account: account, inbox: inbox, conversation: conversation, author: author,
                                            content: 'Oi', template_params: template_params)
        allow_any_instance_of(Conversation).to receive(:can_reply?).and_return(true) # rubocop:disable RSpec/AnyInstance

        travel_to(3.minutes.from_now) { described_class.new.perform(manual.id) }

        expect(conversation.messages.outgoing.last.additional_attributes['template_params']).to eq(template_params)
      end
    end

    it 'includes attachment when present' do
      file = Rack::Test::UploadedFile.new(Rails.root.join('spec/assets/avatar.png'), 'image/png')
      scheduled_message = create(:scheduled_message, account: account, inbox: inbox, conversation: conversation, author: author, content: nil,
                                                     attachment: file)

      travel_to(3.minutes.from_now) do
        described_class.new.perform(scheduled_message.id)

        expect(conversation.messages.last.attachments.count).to eq(1)
      end
    end

    it 'marks as failed on error' do
      allow(Messages::MessageBuilder).to receive(:new).and_raise(StandardError, 'boom')

      travel_to(3.minutes.from_now) do
        described_class.new.perform(scheduled_message.id)

        expect(scheduled_message.reload.status).to eq('failed')
      end
    end

    it 'skips when not pending' do
      draft = create(:scheduled_message, account: account, inbox: inbox, conversation: conversation, author: author, status: :draft,
                                         scheduled_at: nil)

      travel_to(3.minutes.from_now) do
        expect { described_class.new.perform(draft.id) }.not_to(change { conversation.messages.count })
      end
    end

    it 'skips when not due' do
      future = create(:scheduled_message, account: account, inbox: inbox, conversation: conversation, author: author,
                                          scheduled_at: 10.minutes.from_now)

      travel_to(3.minutes.from_now) do
        expect { described_class.new.perform(future.id) }.not_to(change { conversation.messages.count })
      end
    end

    context 'when the contact opted out of marketing after the message was scheduled' do
      before { conversation.contact.update!(marketing_opt_out: true) }

      it 'fails a marketing message with the reason, without sending it' do
        scheduled_message.update!(marketing: true)

        travel_to(3.minutes.from_now) do
          described_class.new.perform(scheduled_message.id)

          expect(scheduled_message.reload).to have_attributes(status: 'failed',
                                                              failure_reason: I18n.t('scheduled_messages.marketing_opt_out', locale: account.locale))
          expect(conversation.messages.where(message_type: :outgoing)).to be_empty
        end
      end

      it 'still sends a message that is not marketing' do
        travel_to(3.minutes.from_now) do
          described_class.new.perform(scheduled_message.id)

          expect(scheduled_message.reload.status).to eq('sent')
        end
      end
    end

    context 'with post-sale messages (marketing scheduled by an automation)' do
      let(:zone) { ActiveSupport::TimeZone['America/Sao_Paulo'] }
      let(:rule) { create(:automation_rule, account: account) }

      def schedule(at, conversation: self.conversation, author: rule, marketing: true)
        travel_to(zone.parse(at) - 5.minutes) do
          create(:scheduled_message, account: account, inbox: conversation.inbox, conversation: conversation, author: author,
                                     marketing: marketing, scheduled_at: zone.parse(at))
        end
      end

      def perform_at(local_time, *scheduled_messages)
        travel_to(zone.parse(local_time)) { scheduled_messages.each { |sm| described_class.new.perform(sm.id) } }
      end

      it 'postpones one due off-hours to the next opening, still pending, without sending it' do
        post_sale = schedule('2027-06-03 23:05')

        perform_at('2027-06-03 23:10', post_sale)

        expect(post_sale.reload).to have_attributes(status: 'pending', scheduled_at: zone.parse('2027-06-04 08:00'))
        expect(conversation.messages.where(message_type: :outgoing)).to be_empty
      end

      it 'sends it in a resolved conversation, which stays resolved' do
        conversation.update!(status: :resolved)
        post_sale = schedule('2027-06-04 08:00')

        perform_at('2027-06-04 08:00', post_sale)

        expect(post_sale.reload.status).to eq('sent')
        expect(conversation.reload.status).to eq('resolved')
      end

      it 'sends one of two due together for the same contact and moves the other to the next opening' do
        other_conversation = create(:conversation, account: account, inbox: create(:inbox, account: account), contact: conversation.contact)
        first = schedule('2027-06-04 10:00')
        second = schedule('2027-06-04 10:00', conversation: other_conversation)

        perform_at('2027-06-04 10:00', first, second)

        expect(first.reload.status).to eq('sent')
        expect(second.reload).to have_attributes(status: 'pending', scheduled_at: zone.parse('2027-06-05 08:00'))
      end

      it 'sends a reminder (not marketing) off-hours, and it does not count for the daily limit' do
        reminder = schedule('2027-06-04 07:00', marketing: false)
        post_sale = schedule('2027-06-04 08:00')

        perform_at('2027-06-04 07:00', reminder)
        perform_at('2027-06-04 08:00', post_sale)

        expect(reminder.reload.status).to eq('sent')
        expect(post_sale.reload.status).to eq('sent')
      end

      it 'sends a marketing message scheduled by hand off-hours' do
        manual = schedule('2027-06-03 23:05', author: author)

        perform_at('2027-06-03 23:10', manual)

        expect(manual.reload.status).to eq('sent')
      end
    end

    context 'when the WhatsApp number cannot send at the scheduled time' do
      let(:channel) do
        create(:channel_whatsapp, account: account, provider: 'baileys', provider_connection: { 'connection' => 'close' },
                                  sync_templates: false, validate_provider_config: false)
      end
      let(:inbox) { channel.inbox }

      before { create(:inbox_member, user: author, inbox: inbox) }

      it 'fails with the reason and mentions the author in a private note' do
        travel_to(3.minutes.from_now) do
          described_class.new.perform(scheduled_message.id)

          expect(scheduled_message.reload.status).to eq('failed')
          expect(scheduled_message.failure_reason).to eq(I18n.t('whatsapp_send_block.disconnected'))
          note = conversation.messages.last
          expect(note.private).to be(true)
          expect(note.content).to include("mention://user/#{author.id}/")
          expect(conversation.messages.where(private: false, message_type: :outgoing)).to be_empty
        end
      end

      it 'moves a recurring series on to its next date' do
        recurring = create(:recurring_scheduled_message, conversation: conversation, author: author)
        scheduled_message.update!(recurring_scheduled_message: recurring)

        travel_to(3.minutes.from_now) do
          expect { described_class.new.perform(scheduled_message.id) }
            .to change { recurring.scheduled_messages.count }.by(1)
        end
      end
    end

    context 'when the message moves the contact to the next stage after sending' do
      let(:contact) { conversation.contact }
      let(:pipeline) { create(:pipeline, account: account) }
      let(:acompanhamento) { pipeline.stages.find_by(name: 'Acompanhamento') }
      let(:retorno) { pipeline.stages.find_by(name: 'Retorno') }
      let!(:entry) { create(:pipeline_entry, pipeline: pipeline, contact: contact, stage: acompanhamento) }
      let(:rule) { create(:automation_rule, account: account) }
      let(:advancing) do
        create(:scheduled_message, account: account, inbox: inbox, conversation: conversation, author: rule,
                                   advance_on_send: true, watched_stage: acompanhamento)
      end

      def send_it(scheduled_message = advancing)
        travel_to(3.minutes.from_now) { described_class.new.perform(scheduled_message.id) }
      end

      it 'moves the contact to the next open stage once the message is sent' do
        send_it

        expect(advancing.reload.status).to eq('sent')
        expect(entry.reload.stage).to eq(retorno)
        expect(entry.events.last).to have_attributes(
          source: 'automation', from_stage_id: acompanhamento.id, to_stage_id: retorno.id,
          reason: I18n.t('pipelines.events.advanced_after_message', locale: account.locale)
        )
      end

      it 'keeps the contact on the last stage before Ganho' do
        entry.update!(stage: retorno)
        advancing.update!(watched_stage: retorno)

        send_it

        expect(advancing.reload.status).to eq('sent')
        expect(entry.reload.stage).to eq(retorno)
      end

      it 'does not move the contact when the message is canceled because the contact left the stage' do
        entry.update!(stage: retorno)

        send_it

        expect(advancing.reload.status).to eq('failed')
        expect(entry.reload.stage).to eq(retorno)
        expect(entry.events).to be_empty
      end

      it 'does not move the contact when the message fails' do
        advancing.update!(marketing: true)
        contact.update!(marketing_opt_out: true)

        send_it

        expect(advancing.reload.status).to eq('failed')
        expect(entry.reload.stage).to eq(acompanhamento)
      end

      it 'does not move the contact while the message is held' do
        advancing.update!(status: :held)

        send_it

        expect(entry.reload.stage).to eq(acompanhamento)
      end

      it 'does not move the contact when the option is off' do
        advancing.update!(advance_on_send: false)

        send_it

        expect(advancing.reload.status).to eq('sent')
        expect(entry.reload.stage).to eq(acompanhamento)
      end
    end
  end
end
