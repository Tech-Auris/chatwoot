require 'rails_helper'

RSpec.describe VirtualClinic::Schedule do
  let(:zone) { ActiveSupport::TimeZone['America/Sao_Paulo'] }
  let(:now) { zone.local(2026, 12, 18, 10, 0) } # a Friday

  def next_after(schedule)
    described_class.new(schedule, zone).next_after(now)
  end

  it 'runs every day at the time, in the clinic time zone' do
    expect(next_after('kind' => 'daily', 'time' => '08:00')).to eq(zone.local(2026, 12, 19, 8, 0))
    expect(next_after('kind' => 'daily', 'time' => '18:30')).to eq(zone.local(2026, 12, 18, 18, 30))
  end

  it 'runs on the chosen weekdays and on a day of the month' do
    expect(next_after('kind' => 'weekly', 'weekdays' => [1], 'time' => '07:00')).to eq(zone.local(2026, 12, 21, 7, 0))
    expect(next_after('kind' => 'monthly', 'day' => 31, 'time' => '09:00')).to eq(zone.local(2026, 12, 31, 9, 0))
  end

  it 'runs once, and never again' do
    expect(next_after('kind' => 'once', 'date' => '2026-12-20', 'time' => '09:00')).to eq(zone.local(2026, 12, 20, 9, 0))
    expect(next_after('kind' => 'once', 'date' => '2026-12-01', 'time' => '09:00')).to be_nil
  end

  it 'says what is wrong' do
    expect(described_class.new({ 'kind' => 'daily', 'time' => '25:00' }, zone).problem).to be_present
    expect(described_class.new({ 'kind' => 'weekly', 'time' => '08:00' }, zone).problem).to be_present
  end
end
