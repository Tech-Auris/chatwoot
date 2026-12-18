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

  it 'covers every procedure of the unit only with the rule on, minus the exclusions' do
    insurer = create(:clinic_insurer)
    procedure = create(:clinic_procedure, clinic_unit: insurer.clinic_unit)
    expect(insurer.covers_by_unit_rule?(procedure)).to be(false)

    insurer.update!(procedures_scope: 'all', procedure_exclusions_attributes: [{ clinic_procedure_id: procedure.id, notes: 'Não cobre' }])
    expect(insurer.covers_by_unit_rule?(procedure)).to be(false)
    expect(insurer.covers_by_unit_rule?(create(:clinic_procedure, clinic_unit: insurer.clinic_unit))).to be(true)

    insurer.update!(procedure_exclusions_attributes: [{ id: insurer.procedure_exclusions.first.id, _destroy: true }])
    expect(insurer.reload.covers_by_unit_rule?(procedure)).to be(true)
  end

  it 'refuses an unknown procedures scope and an exclusion of another unit or twice the same procedure' do
    insurer = create(:clinic_insurer)
    procedure = create(:clinic_procedure, clinic_unit: insurer.clinic_unit)
    insurer.procedure_exclusions.create!(clinic_procedure: procedure)

    expect(build(:clinic_insurer, procedures_scope: 'some')).not_to be_valid
    expect(insurer.procedure_exclusions.build(clinic_procedure: create(:clinic_procedure))).not_to be_valid
    expect(insurer.procedure_exclusions.build(clinic_procedure: procedure)).not_to be_valid
  end

  it 'logs plan changes on the account of the unit' do
    plan = create(:clinic_insurance_plan)

    expect { plan.update!(active: false) }.to change { ActivityLog.where(account_id: plan.clinic_insurer.clinic_unit.account_id).count }.by(1)
  end
end
