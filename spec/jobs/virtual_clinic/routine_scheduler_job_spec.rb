require 'rails_helper'

RSpec.describe VirtualClinic::RoutineSchedulerJob do
  let(:account) { create(:account, reporting_timezone: 'America/Sao_Paulo') }
  let(:owner) { create(:user, account: account) }
  let(:zone) { ActiveSupport::TimeZone['America/Sao_Paulo'] }

  def routine(schedule)
    account.virtual_clinic_routines.create!(owner: owner, agent_key: 'manager', prompt: 'Resumo', schedule: schedule)
  end

  it 'runs a routine at its time in the clinic time zone, once' do
    daily = travel_to(zone.local(2026, 12, 18, 7, 0)) { routine('kind' => 'daily', 'time' => '08:00') }
    expect(daily.next_run_at).to eq(zone.local(2026, 12, 18, 8, 0))

    travel_to(zone.local(2026, 12, 18, 7, 59)) { described_class.perform_now }
    expect(VirtualClinic::RoutineRunJob).not_to have_been_enqueued

    travel_to(zone.local(2026, 12, 18, 8, 0, 30)) do
      described_class.perform_now
      described_class.perform_now
    end

    expect(VirtualClinic::RoutineRunJob).to have_been_enqueued.with(daily.id).exactly(:once)
    expect(daily.reload.next_run_at).to eq(zone.local(2026, 12, 19, 8, 0))
  end

  it 'never runs a paused routine' do
    paused = travel_to(zone.local(2026, 12, 18, 7, 0)) { routine('kind' => 'daily', 'time' => '08:00') }
    paused.update!(status: :paused)

    travel_to(zone.local(2026, 12, 18, 8, 1)) { described_class.perform_now }

    expect(VirtualClinic::RoutineRunJob).not_to have_been_enqueued
  end

  it 'finishes a routine that runs only once' do
    once = travel_to(zone.local(2026, 12, 18, 7, 0)) { routine('kind' => 'once', 'date' => '2026-12-18', 'time' => '08:00') }

    travel_to(zone.local(2026, 12, 18, 8, 1)) { described_class.perform_now }

    expect(once.reload).to have_attributes(status: 'finished', next_run_at: nil)
  end
end
