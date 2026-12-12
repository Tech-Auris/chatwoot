require 'rails_helper'

RSpec.describe Dispatcher do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account, greeting_enabled: true, greeting_message: 'Olá!') }
  let(:contact) { create(:contact, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }

  def receive_message
    create(:message, account: account, inbox: inbox, conversation: conversation, sender: contact, message_type: :incoming)
  end

  before { conversation }

  # A suspended account keeps the patients' messages for the delinquency
  # ladder, but nothing may answer or relay them: no AI, n8n or account
  # webhook, automation, flow, notification or auto-reply.
  context 'when the account holds messages for the delinquency ladder' do
    before do
      account.update!(status: :suspended, billing_overdue_since: 11.days.ago, billing_hold_status: :suspended,
                      billing_suspended_at: 1.day.ago)
    end

    it 'keeps the message without reacting to it' do
      expect(AgentBotListener.instance).not_to receive(:message_created)

      expect { receive_message }.not_to have_enqueued_job(EventDispatcherJob)
      expect(conversation.messages.incoming.count).to eq(1)
      expect(conversation.messages.template).to be_empty
    end
  end

  context 'when the account is running' do
    it 'dispatches as usual' do
      expect { receive_message }.to have_enqueued_job(EventDispatcherJob).at_least(:once)
      expect(conversation.messages.template).to be_present
    end
  end
end
