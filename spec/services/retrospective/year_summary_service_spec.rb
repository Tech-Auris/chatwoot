require 'rails_helper'

RSpec.describe Retrospective::YearSummaryService do
  subject(:summary) { described_class.new(account: account, from: from, to: to).perform }

  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:ai_user) { create(:user, account: account) }
  let(:tz) { ActiveSupport::TimeZone['America/Sao_Paulo'] }
  let(:from) { tz.local(2026, 1, 1) }
  let(:to) { tz.local(2026, 12, 14).end_of_day }
  # Tuesday, 10/03/2026 at 10:00 — the clinic is open.
  let(:open_time) { tz.local(2026, 3, 10, 10) }
  let(:slides) { summary['slides'].index_by { |slide| slide['key'] } }

  before do
    InstallationConfig.where(name: 'SECRETARY_AI_USER_ID').first_or_create!(value: ai_user.id.to_s, locked: false)
    stub_const("#{described_class}::MINIMUMS", described_class::MINIMUMS.transform_values { 2 })
    stub_const("#{described_class}::SECONDS_SAVED_PER_AI_MESSAGE", 3600)
  end

  def conversation
    create(:conversation, account: account, inbox: inbox, created_at: open_time)
  end

  def ai_reply(conversation, at: open_time)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing, sender: ai_user, created_at: at)
  end

  def appointment(at: open_time, status: :scheduled)
    create(:appointment, account: account, conversation: conversation, status: status, created_at: at)
  end

  it 'shows the AI conversations, the hours given back and the appointments, with their chips' do
    first = conversation
    3.times { ai_reply(first) }
    ai_reply(conversation)
    create_list(:message, 2, account: account, inbox: inbox, conversation: first, message_type: :outgoing)
    2.times { appointment(at: tz.local(2026, 10, 5)) }
    appointment(at: tz.local(2026, 4, 5))
    appointment(status: :canceled)

    expect(slides['ai_conversations']).to include('value' => 2, 'chip' => { 'messages' => 4 })
    expect(slides['hours_saved']).to include('value' => 4, 'days' => 0)
    expect(slides['appointments']).to include('value' => 3, 'chip' => { 'month' => '2026-10', 'count' => 2 })
    expect(summary).to include('from' => from.iso8601, 'to' => to.iso8601)
  end

  it 'replaces a KPI below its minimum with the next reserve, keeping the slide order' do
    2.times { ai_reply(conversation) }
    2.times { appointment }
    create(:contact, account: account, created_at: open_time)

    expect(summary['slides'].pluck('key')).to eq(%w[ai_conversations hours_saved appointments new_contacts])
  end

  it 'shows at most six slides' do
    stub_const("#{described_class}::MINIMUMS", described_class::MINIMUMS.transform_values { 0 })
    ai_reply(conversation)
    create(:reporting_event, account: account, name: 'first_response', user_id: ai_user.id, value: 10, created_at: open_time)

    expect(summary['slides'].pluck('key')).to eq(described_class::KPIS)
  end

  it 'has no slides when fewer than three KPIs are good' do
    replied = conversation
    2.times { ai_reply(replied) }

    expect(summary['slides']).to eq([])
  end

  it 'only counts what happened inside the period' do
    2.times { ai_reply(conversation, at: tz.local(2026, 12, 14, 23, 59)) }
    ai_reply(conversation, at: tz.local(2026, 12, 15))
    ai_reply(conversation, at: tz.local(2025, 12, 31, 23, 59))
    3.times { appointment }

    expect(slides['ai_conversations']['chip']).to eq('messages' => 2)
  end

  it 'takes a custom end of the period (the preview cut)' do
    preview = described_class.new(account: account, from: from, to: tz.local(2026, 12, 9).end_of_day).perform
    ai_reply(conversation, at: tz.local(2026, 12, 10))

    expect(preview['to']).to eq(tz.local(2026, 12, 9).end_of_day.iso8601)
  end

  describe 'after hours' do
    before { 3.times { appointment } }

    it 'uses 19h–8h and the weekend when the inbox has no business hours, and shows the latest one' do
      ai_reply(conversation, at: tz.local(2026, 3, 10, 22, 15))
      ai_reply(conversation, at: tz.local(2026, 3, 11, 1, 30))
      ai_reply(conversation, at: tz.local(2026, 3, 14, 11)) # Saturday
      ai_reply(conversation)

      expect(slides['after_hours']).to include('value' => 3, 'chip' => { 'at' => '2026-03-11T01:30' })
    end

    it "uses the inbox's business hours when they are on" do
      inbox.update!(working_hours_enabled: true, timezone: 'America/Sao_Paulo')
      inbox.working_hours.find_by(day_of_week: 2).update!(open_hour: 9, open_minutes: 0, close_hour: 23, close_minutes: 0)
      ai_reply(conversation, at: tz.local(2026, 3, 10, 22, 15))
      ai_reply(conversation, at: tz.local(2026, 3, 10, 23, 30))
      ai_reply(conversation, at: tz.local(2026, 3, 10, 8, 30))

      expect(slides['after_hours']['value']).to eq(2)
    end
  end

  describe 'follow-ups and response time' do
    before { 3.times { appointment } }

    it 'counts the patients who came back and the follow-ups sent' do
      replied = conversation
      [1, 2].each do |step|
        create(:follow_up, conversation: replied, step: step, outcome: :reengaged, delivery_status: :sent, created_at: open_time)
      end
      create(:follow_up, conversation: conversation, delivery_status: :sent, created_at: open_time)

      expect(slides['reengaged']).to include('value' => 2, 'chip' => { 'sent' => 3 })
    end

    it 'shows the median AI first response with the busiest day, and drops it above one minute' do
      [4, 6, 30].each do |seconds|
        create(:reporting_event, account: account, name: 'first_response', user_id: ai_user.id, value: seconds, created_at: open_time)
      end
      conversation

      expect(slides['response_time']).to include('value' => 6, 'chip' => { 'date' => '2026-03-10', 'count' => 4 })

      create_list(:reporting_event, 3, account: account, name: 'first_response', user_id: ai_user.id, value: 600, created_at: open_time)
      expect(described_class.new(account: account, from: from, to: to).perform['slides'].pluck('key')).not_to include('response_time')
    end
  end
end
