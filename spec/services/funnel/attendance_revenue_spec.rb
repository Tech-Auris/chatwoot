require 'rails_helper'

RSpec.describe Funnel::AttendanceRevenue do
  let(:account) { create(:account, average_ticket: 300, revenue_tracking_enabled: true) }
  let(:conversation) { create(:conversation, account: account) }

  def attend(appointment = nil, at: Time.current)
    create(:funnel_stage_change, account: account, conversation_id: conversation.id, inbox_id: conversation.inbox_id,
                                 contact_id: conversation.contact_id, new_stage: 'Comparecimento (ganho)',
                                 appointment: appointment, created_at: at)
  end

  it 'adds up the realized value of each cycle, else the expected value, else the average ticket' do
    attend(create(:appointment, account: account, conversation: conversation, realized_amount_cents: 150_000, expected_amount_cents: 1))
    attend(create(:appointment, account: account, conversation: conversation, expected_amount_cents: 80_000))
    attend

    expect(described_class.new(account: account).by_conversation).to eq(conversation.id => 260_000)
  end

  it 'counts an appointment once when the card entered the stage twice' do
    appointment = create(:appointment, account: account, conversation: conversation, realized_amount_cents: 150_000)
    2.times { attend(appointment) }

    expect(described_class.new(account: account).by_conversation).to eq(conversation.id => 150_000)
  end

  it 'only counts the attendances in the period' do
    attend(at: 2.months.ago)

    expect(described_class.new(account: account, range: 1.week.ago..Time.current).by_conversation).to eq({})
  end

  it 'is empty when the account does not calculate revenue' do
    account.update!(revenue_tracking_enabled: false)
    attend

    expect(described_class.new(account: account).by_conversation).to eq({})
  end
end
