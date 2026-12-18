require 'rails_helper'

RSpec.describe ClinicInsurer do
  it 'saves its plans with the insurer and keeps their ids on later saves' do
    insurer = create(:clinic_insurer, plans_attributes: [{ name: 'Básico' }, { name: 'Executivo' }])
    basic = insurer.plans.find_by(name: 'Básico')

    insurer.update!(plans_attributes: [{ id: basic.id, name: 'Básico', excluded: true, exclusion_reason: 'Rede restrita' }])

    expect(basic.reload).to have_attributes(excluded: true, exclusion_reason: 'Rede restrita')
    expect(insurer.plans.count).to eq(2)
  end

  it 'needs a reason to exclude a plan and a known plans scope' do
    expect(build(:clinic_insurance_plan, excluded: true)).not_to be_valid
    expect(build(:clinic_insurer, plans_scope: 'some')).not_to be_valid
  end

  it 'logs plan changes on the account of the unit' do
    plan = create(:clinic_insurance_plan)

    expect { plan.update!(active: false) }.to change { ActivityLog.where(account_id: plan.clinic_insurer.clinic_unit.account_id).count }.by(1)
  end
end
