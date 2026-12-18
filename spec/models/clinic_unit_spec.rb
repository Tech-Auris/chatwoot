require 'rails_helper'

RSpec.describe ClinicUnit do
  let(:unit) { create(:clinic_unit) }

  it 'keeps the Dashboard limits' do
    unit.assign_attributes(references: %w[a b c d], cancellation_rules: Array.new(11, 'regra'))

    expect(unit).not_to be_valid
    expect(unit.errors.attribute_names).to include(:references, :cancellation_rules)
  end

  it 'takes minutes from 0 to 60 in steps of 5, and nil as "não informado"' do
    expect(unit.tap { |u| u.late_tolerance_minutes = 15 }).to be_valid
    expect(unit.tap { |u| u.late_tolerance_minutes = nil }).to be_valid
    expect(unit.tap { |u| u.late_tolerance_minutes = 7 }).not_to be_valid
    expect(unit.tap { |u| u.late_tolerance_minutes = 65 }).not_to be_valid
  end

  it 'rejects an unknown policy state, booking field or infrastructure item' do
    unit.assign_attributes(cancellation_policy_state: 'maybe', required_booking_fields: %w[cpf shoe_size], infrastructure: { 'pool' => true })

    expect(unit).not_to be_valid
    expect(unit.errors.attribute_names).to include(:cancellation_policy_state, :required_booking_fields, :infrastructure)
  end

  it 'replaces the differentials in the given order, up to 20' do
    unit.replace_differentials!([{ category: 'team', text: 'B' }, { category: 'result', text: 'A' }])
    expect(unit.differentials.reload.pluck(:text)).to eq(%w[B A])

    expect { unit.replace_differentials!(Array.new(21) { { category: 'other', text: 'x' } }) }.to raise_error(ActiveRecord::RecordInvalid)
    expect(unit.differentials.reload.count).to eq(2)
  end

  it 'upserts business hours by weekday and needs both times on an active day' do
    unit.save_business_hours!([{ weekday: 1, active: true, opens_at: '08:00', closes_at: '18:00' }])
    unit.save_business_hours!([{ weekday: 1, active: true, opens_at: '09:00', closes_at: '18:00' }])

    expect(unit.business_hours.reload.map { |hour| hour.opens_at.strftime('%H:%M') }).to eq(['09:00'])
    expect { unit.save_business_hours!([{ weekday: 2, active: true }]) }.to raise_error(ActiveRecord::RecordInvalid)
  end

  it 'logs its changes in the activity log' do
    unit
    expect { unit.update!(late_tolerance_minutes: 10) }.to change(ActivityLog, :count).by(1)
  end
end
