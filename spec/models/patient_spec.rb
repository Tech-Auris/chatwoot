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

  it 'keeps one patient per contact, while the CPF may repeat' do
    create(:patient, account: account, contact: contact, cpf: '52998224725')

    expect(build(:patient, account: account, contact: contact)).not_to be_valid
    expect(build(:patient, account: account, contact: create(:contact, account: account), cpf: '52998224725')).to be_valid
  end

  it "sets the contact's language from idioma" do
    english = create(:language, code: 'en-us', name: 'English', position: 2)
    create(:patient, account: account, contact: contact, idioma: 'Inglês')

    expect(contact.reload.language_id).to eq(english.id)
  end

  it 'maps a region outside the catalog to its language' do
    spanish = create(:language, code: 'es-es', name: 'Espanhol', position: 3)

    expect(described_class.language_id_for('es-rs')).to eq(spanish.id)
    expect(described_class.language_id_for('klingon')).to be_nil
  end

  it 'refuses a contact from another account' do
    patient = build(:patient, account: account, contact: create(:contact))
    expect(patient).not_to be_valid
  end

  it "waits without a name when it comes from a contact, and shows the contact's name meanwhile" do
    contact.update!(name: 'Gabi 💕')
    patient = create(:patient, account: account, contact: contact, full_name: '   ')

    expect(patient.full_name).to be_nil
    expect(patient.display_name).to eq('Gabi 💕')
    expect(contact.reload.webhook_data[:patient]).to include(full_name: nil)
    expect(build(:patient, account: account, full_name: nil)).not_to be_valid
  end

  it 'finds the names copied from the contact when the person gave nothing else' do
    contact.update!(name: 'Gabi', phone_number: '+5511999990000')
    copied = create(:patient, account: account, contact: contact, full_name: 'Gabi')
    with_cpf = create(:patient, account: account, contact: create(:contact, account: account, name: 'Ana'), full_name: 'Ana', cpf: '52998224725')
    told = create(:patient, account: account, contact: create(:contact, account: account, name: 'Bia'), full_name: 'Beatriz Lima')
    placeholder = create(:patient, account: account, contact: create(:contact, account: account), full_name: 'Simulador')

    expect(described_class.with_profile_name).to contain_exactly(copied, placeholder)
    expect(described_class.with_profile_name).not_to include(with_cpf, told)
  end

  it 'is unlinked when the contact is deleted' do
    patient = create(:patient, account: account, contact: contact)
    contact.destroy!
    expect(patient.reload.contact_id).to be_nil
  end

  it "goes in the contact's webhook payload with the Supabase names" do
    create(:patient, account: account, contact: contact, full_name: 'Ana', email: 'ana@example.com', cpf: '52998224725',
                     birth_date: Date.new(2015, 3, 1), health_insurance: 'Unimed', patient_id_erp: 'A-12', info: 'Alergia a dipirona')

    expect(contact.reload.webhook_data[:patient]).to include(
      full_name: 'Ana', 'e-mail': 'ana@example.com', cpf: '52998224725', birth_date: '2015-03-01', health_insurance: 'Unimed',
      patient_id_ERP: 'A-12', info: 'Alergia a dipirona', contact_id: contact.id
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

  describe '.birthday_on' do
    let!(:december) { create(:patient, account: account, birth_date: Date.new(1990, 12, 7)) }
    let!(:leap_day) { create(:patient, account: account, birth_date: Date.new(2000, 2, 29)) }
    let!(:february) { create(:patient, account: account, birth_date: Date.new(1985, 2, 28)) }

    before { create(:patient, account: account, birth_date: nil) }

    it 'finds who was born on that day and month, any year' do
      expect(described_class.birthday_on(Date.new(2026, 12, 7))).to contain_exactly(december)
    end

    it 'counts 29/02 on 28/02 when the year is not a leap year' do
      expect(described_class.birthday_on(Date.new(2027, 2, 28))).to contain_exactly(february, leap_day)
    end

    it 'counts 29/02 only on 29/02 in a leap year' do
      expect(described_class.birthday_on(Date.new(2028, 2, 28))).to contain_exactly(february)
      expect(described_class.birthday_on(Date.new(2028, 2, 29))).to contain_exactly(leap_day)
    end
  end

  describe 'on the Prontuário Auris (Padrão plan)' do
    let(:account) { create(:account, erp_enabled: true) }

    it 'keeps the CPF unique only when the plan is on' do
      create(:patient, account: account, cpf: '52998224725')
      expect(build(:patient, account: account, cpf: '529.982.247-25')).not_to be_valid
      expect(build(:patient, account: account, cpf: nil)).to be_valid

      free = create(:account)
      create(:patient, account: free, cpf: '52998224725')
      expect(build(:patient, account: free, cpf: '52998224725')).to be_valid
    end

    it 'numbers the new patients in sequence per account' do
      first = create(:patient, account: account)
      second = create(:patient, account: account)

      expect([first.record_number, second.record_number]).to eq([1, 2])
      expect(create(:patient, account: create(:account, erp_enabled: true)).record_number).to eq(1)
      expect(create(:patient).record_number).to be_nil
    end

    it 'numbers the patients already registered, in creation order, when the plan is turned on' do
      free = create(:account)
      older = create(:patient, account: free, created_at: 2.days.ago)
      newer = create(:patient, account: free, created_at: 1.day.ago)

      free.update!(erp_enabled: true)

      expect([older.reload.record_number, newer.reload.record_number]).to eq([1, 2])
      expect(create(:patient, account: free).record_number).to eq(3)
    end

    it 'does not delete a patient whose contact has appointments' do
      conversation = create(:conversation, account: account)
      patient = create(:patient, account: account, contact: conversation.contact)
      create(:appointment, account: account, conversation: conversation)

      expect(patient.destroy).to be(false)
      expect(patient.errors[:base]).to be_present
    end
  end
end
