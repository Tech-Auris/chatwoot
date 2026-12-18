require 'rails_helper'

RSpec.describe PatientInsurance do
  let(:account) { create(:account, erp_enabled: true) }
  let(:patient) { create(:patient, account: account) }
  let(:insurer) { create(:clinic_insurer, clinic_unit: create(:clinic_unit, account: account), card_min_digits: 4, card_max_digits: 6) }

  it "checks the number against the insurer's card rule" do
    expect(described_class.new(patient: patient, insurer: insurer, card_number: '123')).not_to be_valid
    expect(described_class.new(patient: patient, insurer: insurer, card_number: '1234567')).not_to be_valid
    expect(described_class.new(patient: patient, insurer: insurer, card_number: '1234')).to be_valid

    insurer.update!(card_validity_required: true)
    expect(described_class.new(patient: patient, insurer: insurer, card_number: '1234')).not_to be_valid
  end

  it "takes only an insurer of the patient's account and a plan of that insurer" do
    other_insurer = create(:clinic_insurer)
    expect(described_class.new(patient: patient, insurer: other_insurer, card_number: '1234')).not_to be_valid

    plan = create(:clinic_insurance_plan)
    expect(described_class.new(patient: patient, insurer: insurer, insurance_plan: plan, card_number: '1234')).not_to be_valid
  end

  it 'flags an expired card without refusing it and keeps a single primary card' do
    first = described_class.create!(patient: patient, insurer: insurer, card_number: '1111', card_valid_until: 1.day.ago, primary: true)
    second = described_class.create!(patient: patient, insurer: insurer, card_number: '2222', primary: true)

    expect(first.expired?).to be(true)
    expect([first.reload.primary, second.primary]).to eq([false, true])
  end

  it 'keeps the holder name optional and blank when the patient is the holder' do
    insurance = described_class.create!(patient: patient, insurer: insurer, card_number: '1234', holder_name: '  Ana   Souza ')
    expect(insurance.holder_name).to eq('Ana Souza')

    insurance.update!(holder_name: ' ')
    expect(insurance.holder_name).to be_nil
  end
end
