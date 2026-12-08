require 'rails_helper'

RSpec.describe RecurringScheduledMessages::RecurrenceCalculatorService do
  let(:zone) { Time.find_zone('America/Sao_Paulo') }

  def next_date(rule, last_date)
    described_class.new(recurrence_rule: rule, last_date: last_date, time_zone: 'America/Sao_Paulo').next_date
  end

  it 'keeps a weekly send at 21:30 in Brasília on the right weekday' do
    monday = zone.local(2026, 12, 7, 21, 30)
    rule = { frequency: 'weekly', interval: 1, week_days: [1, 3] }

    expect(next_date(rule, monday)).to eq(zone.local(2026, 12, 9, 21, 30))
  end

  it 'keeps a monthly "2nd monday" at 22:00 in Brasília' do
    last = zone.local(2026, 12, 14, 22, 0)
    rule = { frequency: 'monthly', interval: 1, monthly_type: 'day_of_week', monthly_week: 2, monthly_weekday: 1 }

    expect(next_date(rule, last)).to eq(zone.local(2027, 1, 11, 22, 0))
  end
end
