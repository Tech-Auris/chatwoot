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
    create(:appointment, :native, account: account, professional: professional, scheduled_for: zone.parse('2026-12-21 09:30'),
                                  ends_at: zone.parse('2026-12-21 10:15'))
    create(:appointment, :native, account: account, professional: professional, scheduled_for: zone.parse('2026-12-21 09:00'), status: :canceled)

    expect(starts).to eq(%w[2026-12-21T09:00:00-03:00 2026-12-21T10:30:00-03:00])
  end

  it "blocks the time of the professional's appointments still in the clinic's ERP, matched by the ERP code" do
    professional.update!(integration_code: '55')
    create(:appointment, account: account, erp_source: create(:erp_source), external_id: '1', professional_external_id: '55',
                         scheduled_for: zone.parse('2026-12-21 09:30'), ends_at: zone.parse('2026-12-21 10:15'))

    expect(starts).to eq(%w[2026-12-21T09:00:00-03:00 2026-12-21T10:30:00-03:00])
  end

  it 'ignores appointments of the funnel sync and of other ERP professionals' do
    professional.update!(integration_code: '55')
    create(:appointment, account: account, erp_source: create(:erp_source), external_id: '1', professional_external_id: '99',
                         scheduled_for: zone.parse('2026-12-21 09:30'), ends_at: zone.parse('2026-12-21 10:15'))
    create(:appointment, account: account, professional: professional, scheduled_for: zone.parse('2026-12-21 09:30'),
                         ends_at: zone.parse('2026-12-21 10:15'))

    expect(starts).to include('2026-12-21T09:30:00-03:00')
  end

  it "takes the professional's appointments in another unit into account" do
    create(:appointment, :native, account: account, professional: professional, clinic_unit: create(:clinic_unit, account: account),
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

  describe 'filters for the Agenda Agent' do
    let(:procedure) { create(:clinic_procedure, clinic_unit: unit, duration_minutes: 30, price_state: 'amount', base_price_cents: 20_000) }
    let(:other_link) { create(:professional_unit, professional: create(:professional, account: account, name: 'Zé'), clinic_unit: unit) }

    def search(**)
      described_class.new(account: account, from: monday, to: monday, duration: 30, **)
    end

    before { other_link.schedules.create!(weekday: 1, starts_at: '09:00', ends_at: '10:00') }

    it 'gives each slot the unit name, the ready date fields and, with a procedure, the price' do
      slot = search(procedure: procedure).perform.first

      expect(slot).to include(clinic_unit_name: unit.name, date: '21/12/2026', weekday: 'seg', time: '09:00',
                              price: { state: 'amount', amount: 200.0 })
    end

    it 'offers only the professionals who perform the procedure: the ones with a price line, or everyone without lines' do
      expect(search(procedure: procedure).perform.pluck(:professional_id).uniq).to contain_exactly(professional.id, other_link.professional_id)

      link.prices.create!(clinic_procedure: procedure, price_state: 'amount', amount_cents: 25_000)
      slots = search(procedure: procedure).perform

      expect(slots.pluck(:professional_id).uniq).to eq([professional.id])
      expect(slots.first[:price]).to eq(state: 'amount', amount: 250.0)
    end

    it 'keeps only the professionals who take the insurer, and says not_covered when nobody does' do
      unit.update!(insurance_acceptance: 'listed')
      insurer = create(:clinic_insurer, clinic_unit: unit)
      link.prices.create!(clinic_procedure: procedure, clinic_insurer: insurer, price_state: 'copay', amount_cents: 3_000)

      expect(search(procedure: procedure, insurer: insurer).perform.pluck(:professional_id).uniq).to eq([professional.id])

      link.prices.destroy_all
      service = search(procedure: procedure, insurer: insurer)
      expect(service.perform).to eq([])
      expect(service.empty_reason).to eq('not_covered')
      expect(service.next_available_date).to be_nil
    end

    it "filters by the professional's age range" do
      professional.update!(age_scope: 'range', min_age: 18)

      expect(search(patient_age: 10).perform.pluck(:professional_id).uniq).to eq([other_link.professional_id])
      other_link.professional.update!(age_scope: 'range', max_age: 5)
      expect(search(patient_age: 10).empty_reason).to eq('no_professional_for_age')
    end

    it 'filters by weekday, period and start time' do
      link.schedules.create!(weekday: 1, starts_at: '14:00', ends_at: '15:00')

      expect(search(period: 'tarde').perform.pluck(:time)).to eq(%w[14:00 14:30])
      expect(search(after: '10:00', professional_id: [professional.id]).perform.pluck(:time)).to eq(%w[10:00 10:30 14:00 14:30])
      expect(search(weekdays: [2]).perform).to eq([])
    end

    it 'caps the slots per professional a day and in total, earliest first, telling it was cut' do
      service = search(per_day: 1, limit: 1)

      expect(service.perform.pluck(:starts_at, :professional_name)).to eq([['2026-12-21T09:00:00-03:00', professional.name]])
      expect(service).to be_truncated
      expect(search(per_day: 1).perform.size).to eq(2)
    end

    it 'says the agenda is full and finds the next date with a slot' do
      [link, other_link].each do |item|
        ScheduleBlock.create!(account: account, clinic_unit: unit, professional: item.professional,
                              starts_at: zone.parse('2026-12-21 08:00'), ends_at: zone.parse('2026-12-21 12:00'))
      end
      service = search

      expect(service.empty_reason).to eq('fully_booked')
      expect(service.next_available_date).to eq('2026-12-28')
      expect(search(weekdays: [2]).empty_reason).to eq('no_schedule')
    end
  end
end
