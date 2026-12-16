require 'rails_helper'

RSpec.describe ClinicProcedure do
  it 'keeps the price as a state: an amount needs a value, the other states drop it' do
    expect(build(:clinic_procedure, price_state: 'amount')).not_to be_valid

    procedure = create(:clinic_procedure, price_state: 'amount', base_price_cents: 25_000)
    procedure.update!(price_state: 'on_request')

    expect(procedure.reload.base_price_cents).to be_nil
    expect(build(:clinic_procedure, price_state: 'maybe')).not_to be_valid
  end

  it 'takes an 8-digit TUSS and a positive duration' do
    expect(build(:clinic_procedure, tuss_code: '1234567')).not_to be_valid
    expect(build(:clinic_procedure, tuss_code: '40304361', duration_minutes: 30)).to be_valid
    expect(build(:clinic_procedure, duration_minutes: 0)).not_to be_valid
  end

  it 'only takes a category of its own unit' do
    procedure = build(:clinic_procedure, category: create(:clinic_procedure_category))

    expect(procedure).not_to be_valid
  end

  it 'feeds the unit scope with the categories that have an active procedure' do
    unit = create(:clinic_unit)
    imaging = create(:clinic_procedure_category, clinic_unit: unit, kind: create(:procedure_category_kind, name: 'Exames de Imagem'))
    custom = create(:clinic_procedure_category, clinic_unit: unit, name: 'Check-up executivo')
    create(:clinic_procedure_category, clinic_unit: unit)
    create(:clinic_procedure, clinic_unit: unit, category: imaging)
    create(:clinic_procedure, clinic_unit: unit, category: custom, active: false)

    expect(unit.scope_categories).to eq(['Exames de Imagem'])
  end
end
