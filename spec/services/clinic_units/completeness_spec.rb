require 'rails_helper'

RSpec.describe ClinicUnits::Completeness do
  let(:unit) { create(:clinic_unit) }

  it 'lists the blank critical fields of a new unit' do
    result = described_class.new(unit).as_json

    expect(result[:score]).to eq(0)
    expect(result[:missing].select { |item| item[:critical] }.pluck(:field)).to contain_exactly(
      :business_hours, :late_tolerance_minutes, :cancellation_policy, :insurance_acceptance
    )
  end

  it 'counts "the clinic has no such policy" as filled and reaches 100' do
    unit.update!(email: 'u@example.com', phones: [{ number: '1133334444' }], street: 'Rua A', city: 'São Paulo',
                 late_tolerance_minutes: 0, arrival_advance_minutes: 15, min_booking_notice_minutes: 60,
                 cancellation_policy_state: 'none', rescheduling_policy_state: 'rules', no_show_policy_state: 'none',
                 not_performed_state: 'none', insurance_acceptance: 'listed')
    unit.save_business_hours!([{ weekday: 1, active: true, opens_at: '08:00', closes_at: '18:00' }])

    expect(described_class.new(unit.reload).as_json).to eq(score: 100, missing: [])
  end
end
