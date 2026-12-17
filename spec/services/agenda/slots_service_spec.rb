require 'rails_helper'

RSpec.describe Agenda::SlotsService do
  let(:account) { create(:account) }
  let(:unit) { create(:clinic_unit, account: account) }
  let(:professional) { create(:professional, account: account) }
  let(:link) { create(:professional_unit, professional: professional, clinic_unit: unit) }
  # Monday, 21/12/2026.
  let(:monday) { Date.new(2026, 12, 21) }
  let(:zone) { Time.find_zone('America/Sao_Paulo') }

  before do
    travel_to Time.zone.parse('2026-12-18 12:00:00 UTC')
    link.schedules.create!(weekday: 1, starts_at: '09:00', ends_at: '11:00')
  end

  def starts(from: monday, to: monday, duration: 30, **)
    described_class.new(account: account, from: from, to: to, duration: duration, **).perform.pluck(:starts_at)
  end

  it "lists the slots of the professional's weekly schedule in the unit's time zone" do
    expect(starts).to eq(%w[09:00 09:30 10:00 10:30].map { |time| "2026-12-21T#{time}:00-03:00" })
  end

  it 'uses the duration asked for' do
    expect(starts(duration: 60)).to eq(%w[2026-12-21T09:00:00-03:00 2026-12-21T10:00:00-03:00])
  end

  it 'leaves out the slots taken by open appointments, but not by cancelled ones' do
    create(:appointment, account: account, professional: professional, scheduled_for: zone.parse('2026-12-21 09:30'),
                         ends_at: zone.parse('2026-12-21 10:15'))
    create(:appointment, account: account, professional: professional, scheduled_for: zone.parse('2026-12-21 09:00'), status: :canceled)

    expect(starts).to eq(%w[2026-12-21T09:00:00-03:00 2026-12-21T10:30:00-03:00])
  end

  it "takes the professional's appointments in another unit into account" do
    create(:appointment, account: account, professional: professional, clinic_unit: create(:clinic_unit, account: account),
                         scheduled_for: zone.parse('2026-12-21 10:00'))

    expect(starts).not_to include('2026-12-21T10:00:00-03:00')
  end

  it "leaves out the professional's blocks and the whole unit's blocks" do
    ScheduleBlock.create!(account: account, clinic_unit: unit, professional: professional,
                          starts_at: zone.parse('2026-12-21 09:00'), ends_at: zone.parse('2026-12-21 09:30'))
    ScheduleBlock.create!(account: account, clinic_unit: unit, starts_at: zone.parse('2026-12-21 10:30'), ends_at: zone.parse('2026-12-21 12:00'))
    # Another professional's block doesn't count.
    ScheduleBlock.create!(account: account, clinic_unit: unit, professional: create(:professional, account: account),
                          starts_at: zone.parse('2026-12-21 10:00'), ends_at: zone.parse('2026-12-21 10:30'))

    expect(starts).to eq(%w[2026-12-21T09:30:00-03:00 2026-12-21T10:00:00-03:00])
  end

  it "cuts the schedule to the unit's business hours and skips a closed day" do
    unit.save_business_hours!([{ weekday: 1, active: true, opens_at: '10:00', closes_at: '18:00' }])
    expect(starts).to eq(%w[2026-12-21T10:00:00-03:00 2026-12-21T10:30:00-03:00])

    unit.save_business_hours!([{ weekday: 1, active: false }])
    expect(described_class.new(account: account, from: monday, to: monday, duration: 30).perform).to eq([])
  end

  it "follows the unit's time zone across the day boundary" do
    unit.update!(timezone: 'Asia/Tokyo')
    link.schedules.create!(weekday: 1, starts_at: '07:00', ends_at: '08:00')

    # 07:00 in Tokyo on Monday is still Sunday in UTC.
    expect(starts.first).to eq('2026-12-21T07:00:00+09:00')
    expect(Time.iso8601(starts.first).utc.to_date).to eq(Date.new(2026, 12, 20))
  end

  it 'leaves out the past and the slots within the minimum notice' do
    travel_to zone.parse('2026-12-21 09:10')
    expect(starts).to eq(%w[2026-12-21T09:30:00-03:00 2026-12-21T10:00:00-03:00 2026-12-21T10:30:00-03:00])

    unit.update!(min_booking_notice_minutes: 60)
    expect(starts).to eq(%w[2026-12-21T10:30:00-03:00])
  end

  it 'filters by professional and unit, skipping inactive professionals' do
    other = create(:professional_unit, professional: create(:professional, account: account), clinic_unit: unit)
    other.schedules.create!(weekday: 1, starts_at: '14:00', ends_at: '14:30')
    create(:professional_unit, professional: create(:professional, account: account, active: false), clinic_unit: unit)
      .schedules.create!(weekday: 1, starts_at: '15:00', ends_at: '15:30')

    expect(starts).to include('2026-12-21T14:00:00-03:00')
    expect(starts).not_to include('2026-12-21T15:00:00-03:00')
    expect(starts(professional_id: other.professional_id)).to eq(['2026-12-21T14:00:00-03:00'])
  end
end
