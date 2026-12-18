require 'rails_helper'

RSpec.describe ProfessionalSchedule do
  let(:link) { create(:professional_unit) }

  it 'takes several intervals a day but not overlapping ones' do
    link.replace_schedules!([{ weekday: 1, starts_at: '08:00', ends_at: '12:00' }, { weekday: 1, starts_at: '14:00', ends_at: '18:00' }])
    expect(link.schedules.count).to eq(2)

    expect do
      link.replace_schedules!([{ weekday: 1, starts_at: '08:00', ends_at: '12:00' }, { weekday: 1, starts_at: '11:00', ends_at: '13:00' }])
    end.to raise_error(ActiveRecord::RecordInvalid)
    expect(link.schedules.reload.count).to eq(2)
  end
end
