require 'rails_helper'

RSpec.describe Reports::CampaignRevenue do
  let(:account) { create(:account, average_ticket: 400, revenue_tracking_enabled: true) }
  let(:range) { 1.week.ago..Time.current }
  let(:service) { described_class.new(account: account, range: range) }

  def ad_conversation(ad_id)
    create(:conversation, account: account, additional_attributes: { 'campaign_referral' => { 'source_id' => ad_id } })
  end

  def attend(conversation)
    create(:funnel_stage_change, account: account, conversation_id: conversation.id, inbox_id: conversation.inbox_id,
                                 contact_id: conversation.contact_id, new_stage: 'Comparecimento (ganho)', created_at: 1.day.ago)
  end

  def paid(conversation, cents)
    appointment = create(:appointment, account: account, conversation: conversation, contact: conversation.contact, status: :attended,
                                       attended_at: 1.day.ago)
    appointment.procedures.create!(account: account, procedure_name: 'Botox', amount_paid_cents: cents)
  end

  it 'values attendances without a payment like before, as estimated (same as today)' do
    conversation = ad_conversation('AD_1')
    attend(conversation)

    expect(service.by_source('AD_1' => [conversation.id]))
      .to eq('AD_1' => { revenue_cents: 40_000, estimated_attendance_count: 1, revenue_source: 'estimated' })
  end

  it 'uses what was paid, and adds the attendances without a payment (mixed)' do
    paid_conversation = ad_conversation('AD_1')
    unpaid_conversation = ad_conversation('AD_1')
    [paid_conversation, unpaid_conversation].each { |conversation| attend(conversation) }
    paid(paid_conversation, 150_000)

    expect(service.by_source('AD_1' => [paid_conversation.id, unpaid_conversation.id]))
      .to eq('AD_1' => { revenue_cents: 190_000, estimated_attendance_count: 1, revenue_source: 'mixed' })
  end

  it 'only uses what was paid when every attendance has a payment' do
    conversation = ad_conversation('AD_1')
    attend(conversation)
    paid(conversation, 150_000)

    expect(service.by_source('AD_1' => [conversation.id]))
      .to eq('AD_1' => { revenue_cents: 150_000, estimated_attendance_count: 0, revenue_source: 'real' })
  end

  it 'is empty when the account does not calculate revenue' do
    account.update!(revenue_tracking_enabled: false)
    conversation = ad_conversation('AD_1')
    attend(conversation)

    expect(service.by_source('AD_1' => [conversation.id])).to eq({})
  end
end
