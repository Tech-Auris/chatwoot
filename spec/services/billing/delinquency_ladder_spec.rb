require 'rails_helper'

RSpec.describe Billing::DelinquencyLadder do
  let(:account) { create(:account) }
  let(:ladder) { described_class.new(account) }
  let(:open_invoices) { [] }
  let(:stripe) { instance_double(Integrations::Stripe::Client) }

  def invoice(id: 'in_1', **attributes)
    Stripe::Invoice.construct_from({ id: id, customer: 'cus_1', hosted_invoice_url: "https://invoice.stripe.com/#{id}" }.merge(attributes))
  end

  def events
    account.billing_events.order(:id).pluck(:event)
  end

  before do
    allow(Integrations::Stripe::Client).to receive(:new).and_return(stripe)
    allow(stripe).to receive(:list_invoices) { Stripe::ListObject.construct_from(data: open_invoices) }
  end

  describe 'day 0, the charge failed' do
    it 'turns the AI off at once and keeps the overdue state and the invoice link' do
      freeze_time do
        ladder.start!(invoice: invoice)

        expect(account.reload).to have_attributes(status: 'ai_disabled', billing_overdue_since: Time.current,
                                                  billing_invoice_url: 'https://invoice.stripe.com/in_1',
                                                  status_before_billing: 'active', billing_hold_status: 'ai_disabled')
      end
      expect(account).to be_accessible
      expect(events).to eq(%w[payment_failed ai_disabled_by_billing])
    end

    # Stripe resends events, and each retry of the charge is a new failure.
    it 'does not repeat steps or events when the failure arrives again' do
      ladder.start!(invoice: invoice)
      travel(2.days) { ladder.start!(invoice: invoice) }

      expect(events).to eq(%w[payment_failed ai_disabled_by_billing])
    end

    it 'keeps the AI on while the customer has prepaid token credit' do
      allow(Billing::PrepaidTokenBalance).to receive(:available?).with(account).and_return(true)

      ladder.start!(invoice: invoice)

      expect(account.reload).to be_active
      expect(account).to be_billing_overdue
    end

    it 'leaves an account found with the AI already off as it is' do
      account.ai_disabled_with_message!

      ladder.start!(invoice: invoice)

      expect(account.reload).to be_ai_disabled_with_message
      expect(events).to eq(%w[payment_failed])
    end
  end

  describe 'the daily step' do
    before { ladder.start!(invoice: invoice) }

    it 'does nothing before the tenth day' do
      travel(9.days) { described_class.new(account.reload).advance! }

      expect(account.reload).to be_ai_disabled
    end

    it 'suspends on the tenth day' do
      travel(10.days) { described_class.new(account.reload).advance! }

      expect(account.reload).to be_suspended
      expect(account).to be_holding_messages
      expect(events.last).to eq('account_suspended')
    end

    it 'suspends an account found with the AI already off, and gives it back as found' do
      other = create(:account, status: :ai_disabled_with_message)
      described_class.new(other).start!(invoice: invoice(id: 'in_2'))

      travel(10.days) { described_class.new(other.reload).advance! }
      expect(other.reload).to be_suspended

      described_class.new(other).settle!(invoice: invoice(id: 'in_2'))
      expect(other.reload).to be_ai_disabled_with_message
    end

    # The team gave the customer more time: the ladder stops touching the
    # account until the payment, and says so in the history.
    it 'respects a status the team set by hand' do
      account.active!

      travel(10.days) { described_class.new(account.reload).advance! }
      travel(11.days) { described_class.new(account.reload).advance! }

      expect(account.reload).to be_active
      expect(events.count('billing_manual_override')).to eq(1)
      expect(events).not_to include('account_suspended')
    end
  end

  describe 'the payment' do
    before { ladder.start!(invoice: invoice) }

    it 'gives back the status the account had, clearing the ladder' do
      described_class.new(account.reload).settle!(invoice: invoice)

      expect(account.reload).to have_attributes(status: 'active', billing_overdue_since: nil, billing_hold_status: nil)
      expect(events.last).to eq('account_reactivated')
    end

    it 'brings back a suspended account' do
      travel(15.days) { described_class.new(account.reload).advance! }

      described_class.new(account.reload).settle!(invoice: invoice)

      expect(account.reload).to be_active
      expect(account.billing_suspended_at).to be_nil
    end

    it 'keeps the account on the ladder while another overdue invoice is open' do
      open_invoices << { id: 'in_old', status: 'open', attempted: true, due_date: nil }

      described_class.new(account.reload).settle!(invoice: invoice)

      expect(account.reload).to be_ai_disabled
      expect(account).to be_billing_overdue
    end

    it 'ignores open invoices not yet due' do
      open_invoices << { id: 'in_next', status: 'open', attempted: false, due_date: 3.days.from_now.to_i }

      described_class.new(account.reload).settle!(invoice: invoice)

      expect(account.reload).to be_active
    end

    it 'keeps the status the team set by hand' do
      account.ai_disabled_with_message!

      described_class.new(account.reload).settle!(invoice: invoice)

      expect(account.reload).to be_ai_disabled_with_message
      expect(account).not_to be_billing_overdue
      expect(events).to include('billing_manual_override')
    end

    it 'does nothing for an account that is not overdue, as when the event repeats' do
      described_class.new(account.reload).settle!(invoice: invoice)
      described_class.new(account.reload).settle!(invoice: invoice)

      expect(events.count('account_reactivated')).to eq(1)
    end
  end

  describe 'the messages kept during the suspension' do
    let(:inbox) { create(:inbox, account: account) }
    let(:old_contact) { create(:contact, account: account) }
    let!(:old_conversation) { create(:conversation, account: account, inbox: inbox, contact: old_contact) }
    let!(:old_message) { create(:message, account: account, inbox: inbox, conversation: old_conversation, sender: old_contact) }

    before do
      ladder.start!(invoice: invoice)
      travel(10.days) { described_class.new(account.reload).advance! }
    end

    def receive_during_suspension
      travel(12.days) do
        new_contact = create(:contact, account: account)
        new_conversation = create(:conversation, account: account, inbox: inbox, contact: new_contact)
        create(:message, account: account, inbox: inbox, conversation: new_conversation, sender: new_contact, message_type: :incoming)
        create(:message, account: account, inbox: inbox, conversation: old_conversation, sender: old_contact, message_type: :incoming)
        [new_contact, new_conversation]
      end
    end

    it 'are deleted 30 days into the suspension, leaving the rest of the account intact' do
      kept_ids = Message.where(account: account).ids
      new_contact, new_conversation = receive_during_suspension

      travel(40.days) { described_class.new(account.reload).advance! }

      expect(Message.where(account: account).ids).to match_array(kept_ids)
      expect(kept_ids).to include(old_message.id)
      expect(Conversation.exists?(new_conversation.id)).to be(false)
      expect(Contact.exists?(new_contact.id)).to be(false)
      expect(old_conversation.reload).to be_present
      expect(account.billing_events.find_by(event: 'suspended_messages_purged').metadata)
        .to include('conversations' => 1, 'contacts' => 1)
      expect(account.reload).not_to be_holding_messages
    end

    it 'stay when the account pays within the 30 days' do
      receive_during_suspension
      count = Message.where(account: account).count

      travel(20.days) { described_class.new(account.reload).settle!(invoice: invoice) }
      travel(40.days) { described_class.new(account.reload).advance! }

      expect(Message.where(account: account).count).to eq(count)
    end
  end

  describe 'the notices' do
    let(:noon) { Time.zone.parse('2026-11-10 12:00 -03:00') }

    def notices
      enqueued_jobs.select { |job| job['job_class'] == 'Billing::OverdueNoticeJob' }.map { |job| job['arguments'][1] }
    end

    before { travel_to(noon) }

    it 'warns on the failure, 5 days before, on the last day and on the suspension, with the cycle' do
      ladder.start!(invoice: invoice)
      cycle = account.reload.billing_overdue_since.iso8601
      [1, 5, 9, 10].each do |day|
        travel_to(noon + day.days)
        described_class.new(account.reload).advance!
      end

      expect(notices).to eq(%w[failed reminder last_day suspended])
      expect(enqueued_jobs.last['arguments']).to eq([account.id, 'suspended', cycle])
    end

    it 'warns once on the failure when it arrives again' do
      ladder.start!(invoice: invoice)
      ladder.start!(invoice: invoice)

      expect(notices).to eq(%w[failed])
    end

    it 'sends no reminder after a status change by hand' do
      ladder.start!(invoice: invoice)
      account.reload.active!
      travel_to(noon + 5.days)
      described_class.new(account.reload).advance!

      expect(notices).to eq(%w[failed])
    end

    it 'says the payment was received, for the cycle it closed' do
      ladder.start!(invoice: invoice)
      cycle = account.reload.billing_overdue_since.iso8601
      described_class.new(account.reload).settle!(invoice: invoice)

      expect(enqueued_jobs.last['arguments']).to eq([account.id, 'paid', cycle])
    end

    it 'says nothing when another overdue invoice keeps the account on the ladder' do
      ladder.start!(invoice: invoice)
      open_invoices << invoice(id: 'in_old', attempted: true)
      described_class.new(account.reload).settle!(invoice: invoice)

      expect(notices).to eq(%w[failed])
    end
  end

  describe 'token reasons' do
    it 'turns the AI off for a token reason and gives back the status it found' do
      expect(ladder.hold!(:token_overdue)).to be(true)
      expect(account.reload).to have_attributes(status: 'ai_disabled', status_before_billing: 'active',
                                                billing_ai_hold_reasons: ['token_overdue'])

      expect(described_class.new(account).release!(:token_overdue)).to be(true)
      expect(account.reload).to have_attributes(status: 'active', status_before_billing: nil, billing_ai_hold_reasons: [])
      expect(events).to eq(%w[ai_disabled_by_billing ai_restored_by_billing])
    end

    it 'keeps the AI off while another token reason is left' do
      ladder.hold!(:token_overdue)
      expect(described_class.new(account.reload).hold!(:token_payment_missing)).to be(false)

      described_class.new(account.reload).release!(:token_overdue)
      expect(account.reload).to be_ai_disabled

      described_class.new(account).release!(:token_payment_missing)
      expect(account.reload).to be_active
    end

    it 'does not hold an account the team has with the AI off, and gives it back as found' do
      account.ai_disabled_with_message!

      expect(ladder.hold!(:token_overdue)).to be(false)
      described_class.new(account.reload).release!(:token_overdue)

      expect(account.reload).to be_ai_disabled_with_message
    end

    it 'leaves a status changed by hand alone on release' do
      ladder.hold!(:token_overdue)
      account.reload.active!

      described_class.new(account).release!(:token_overdue)

      expect(account.reload).to be_active
      expect(events).to include('billing_manual_override')
    end

    context 'with the license overdue too' do
      it 'brings the AI back only when both are paid, starting from the license' do
        ladder.start!(invoice: invoice)
        expect(described_class.new(account.reload).hold!(:token_overdue)).to be(false)

        described_class.new(account.reload).settle!(invoice: invoice)
        expect(account.reload).to have_attributes(status: 'ai_disabled', billing_overdue_since: nil, status_before_billing: 'active')

        described_class.new(account).release!(:token_overdue)
        expect(account.reload).to be_active
      end

      it 'brings the AI back only when both are paid, starting from the tokens' do
        ladder.hold!(:token_overdue)
        described_class.new(account.reload).start!(invoice: invoice)
        expect(account.reload.status_before_billing).to eq('active')

        described_class.new(account).release!(:token_overdue)
        expect(account.reload).to be_ai_disabled

        described_class.new(account).settle!(invoice: invoice)
        expect(account.reload).to have_attributes(status: 'active', status_before_billing: nil)
      end

      it 'suspends for the license only, and leaves the AI off for the tokens after the payment' do
        ladder.hold!(:token_overdue)
        described_class.new(account.reload).start!(invoice: invoice)
        travel(10.days) { described_class.new(account.reload).advance! }
        expect(account.reload).to be_suspended

        described_class.new(account).settle!(invoice: invoice)

        expect(account.reload).to have_attributes(status: 'ai_disabled', billing_hold_status: 'ai_disabled')
        expect(account).to be_accessible
      end
    end
  end
end
