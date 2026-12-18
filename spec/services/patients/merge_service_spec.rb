require 'rails_helper'

RSpec.describe Patients::MergeService do
  let(:account) { create(:account, erp_enabled: true) }
  let(:insurer) { create(:clinic_insurer, clinic_unit: create(:clinic_unit, account: account)) }

  it 'keeps the oldest record, fills its blank fields and takes the cards and appointments of the other' do
    older = create(:patient, account: account, full_name: 'Maria', contact: create(:contact, account: account))
    conversation = create(:conversation, account: account)
    newer = create(:patient, account: account, full_name: 'Maria Souza', cpf: '52998224725', city: 'Santos', contact: conversation.contact)
    appointment = create(:appointment, account: account, conversation: conversation)
    card = PatientInsurance.create!(patient: newer, insurer: insurer, card_number: '123', primary: true)

    kept = described_class.new(newer, older).perform

    expect(kept).to eq(older)
    expect(Patient.exists?(newer.id)).to be(false)
    expect(older.reload).to have_attributes(full_name: 'Maria', cpf: '52998224725', city: 'Santos')
    expect(card.reload).to have_attributes(patient_id: older.id, primary: true)
    expect(appointment.reload.contact_id).to eq(older.contact_id)
    expect(ActivityLog.where(auditable_type: 'Patient', auditable_id: older.id, action: 'merge')).to exist
  end

  it 'gives the kept patient without a contact the contact of the other' do
    older = create(:patient, account: account)
    contact = create(:contact, account: account)
    newer = create(:patient, account: account, contact: contact)

    described_class.new(older, newer).perform

    expect(older.reload.contact_id).to eq(contact.id)
  end

  it 'moves the medical record entries, finalized ones included, to the kept patient' do
    older = create(:patient, account: account)
    newer = create(:patient, account: account)
    record = create(:clinical_record, account: account, patient: newer)
    record.finalize!

    described_class.new(older, newer).perform

    expect(record.reload.patient_id).to eq(older.id)
    expect(Patient.exists?(newer.id)).to be(false)
  end
end
