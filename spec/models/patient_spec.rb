require 'rails_helper'

RSpec.describe Patient do
  let(:account) { create(:account) }
  let(:contact) { create(:contact, account: account) }

  it 'keeps only the CPF digits and refuses wrong check digits' do
    patient = create(:patient, account: account, cpf: '529.982.247-25')
    expect(patient.cpf).to eq('52998224725')

    patient.cpf = '529.982.247-26'
    expect(patient).not_to be_valid
    expect(patient.errors.full_messages).to include('CPF is invalid (check the digits)')
  end

  it 'lets several patients share a contact and a CPF' do
    create(:patient, account: account, contact: contact, cpf: '52998224725')
    dependent = build(:patient, account: account, contact: contact, cpf: '52998224725')

    expect(dependent).to be_valid
  end

  it 'refuses a contact from another account' do
    patient = build(:patient, account: account, contact: create(:contact))
    expect(patient).not_to be_valid
  end

  it 'is unlinked when the contact is deleted' do
    patient = create(:patient, account: account, contact: contact)
    contact.destroy!
    expect(patient.reload.contact_id).to be_nil
  end

  it "goes in the contact's webhook payload" do
    create(:patient, account: account, contact: contact, name: 'Ana', cpf: '52998224725', birth_date: Date.new(2015, 3, 1),
                     health_insurance: 'Unimed', erp_patient_id: 'A-12', patient_notes: 'Alergia a dipirona')

    expect(contact.webhook_data[:patients]).to contain_exactly(
      include(name: 'Ana', cpf: '52998224725', birth_date: '2015-03-01', health_insurance: 'Unimed', erp_patient_id: 'A-12',
              patient_notes: 'Alergia a dipirona', contact_id: contact.id)
    )
  end

  it 'tells the open screens of the old and the new contact to reload' do
    account = create(:account)
    old_contact = create(:contact, account: account)
    new_contact = create(:contact, account: account)
    patient = create(:patient, account: account, contact: old_contact)

    expect { patient.update!(contact: new_contact) }.to have_enqueued_job(ActionCableBroadcastJob).with(
      ["account_#{account.id}"], 'patient.updated', { account_id: account.id, id: patient.id, contact_ids: [new_contact.id, old_contact.id] }
    )
  end
end
