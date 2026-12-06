require 'rails_helper'

RSpec.describe Contacts::PiiMasker do
  let(:account) { create(:account) }
  let(:masker) { described_class.new(account) }

  describe '.mask_name' do
    it 'keeps the first name and the initial of the last surname, skipping particles' do
      expect(described_class.mask_name('Maria Silva')).to eq('Maria S.')
      expect(described_class.mask_name('Maria da Silva Souza')).to eq('Maria S.')
      expect(described_class.mask_name('João dos Santos')).to eq('João S.')
      expect(described_class.mask_name('Maria')).to eq('Maria')
    end

    it 'masks a name that is the phone or the e-mail' do
      expect(described_class.mask_name('+5511987654321')).to eq('+55 •• •••••-4321')
      expect(described_class.mask_name('maria@example.com')).to eq('m•••••@•••••')
    end
  end

  describe '.mask_phone' do
    it 'shows the country code and the last 4 digits' do
      expect(described_class.mask_phone('+5511987654321')).to eq('+55 •• •••••-4321')
      expect(described_class.mask_phone('11987654321')).to eq('•• •••••-4321')
    end
  end

  describe '#mask' do
    let(:payload) do
      {
        id: 1, name: 'Equipe', phone_number: '+5511900001111', email: 'clinica@example.com',
        meta: {
          sender: { type: 'contact', id: 7, name: 'Maria Silva', phone_number: '+5511987654321', email: 'maria@example.com',
                    identifier: 'abc', thumbnail: 'https://cdn.example.com/real.png', custom_attributes: { 'cpf' => '123', 'plan' => 'gold' } },
          assignee: { id: 2, name: 'Ana Souza', thumbnail: 'https://cdn.example.com/agent.png', type: 'user' }
        },
        contact_inbox: { source_id: '5511987654321' },
        messages: [{ message_type: 1, source_id: 'wamid.123', content: 'oi' }],
        rows: [{ contact_id: 7, contact_name: 'Maria Silva', contact_thumbnail: 'https://cdn.example.com/real.png' }]
      }
    end

    before { create(:custom_attribute_definition, account: account, attribute_key: 'cpf', attribute_model: 'contact_attribute', sensitive: true) }

    it 'masks the patient data and leaves the team alone' do
      result = masker.mask(payload)
      sender = result[:meta][:sender]

      expect(sender).to include(name: 'Maria S.', phone_number: '+55 •• •••••-4321', email: 'm•••••@•••••', identifier: '•••••')
      expect(sender[:thumbnail]).to eq(described_class.blurred_avatar_url(7))
      expect(sender[:custom_attributes]).to eq('cpf' => '•••••', 'plan' => 'gold')
    end

    it 'keeps the team, the account and the message ids, and masks the channel ids' do
      result = masker.mask(payload)

      expect(result[:meta][:assignee]).to include(name: 'Ana Souza', thumbnail: 'https://cdn.example.com/agent.png')
      expect(result[:name]).to eq('Equipe')
      expect(result[:contact_inbox][:source_id]).to eq('•••••')
      expect(result[:messages].first[:source_id]).to eq('wamid.123')
      expect(result[:rows].first).to include(contact_name: 'Maria S.', contact_thumbnail: described_class.blurred_avatar_url(7))
    end

    it 'masks the same way with string keys' do
      result = masker.mask(payload.deep_stringify_keys)

      expect(result['meta']['sender']).to include('name' => 'Maria S.', 'phone_number' => '+55 •• •••••-4321')
    end
  end

  describe '.restricted?' do
    let(:user) { create(:user, account: account, role: :agent) }
    let(:membership) { account.account_users.find_by(user: user) }

    it 'is true only for a profile without the patient data' do
      expect(described_class.restricted?(membership)).to be(false)

      membership.update!(access_profile: create(:access_profile, account: account, permissions: { 'contacts.view_pii' => false }))

      expect(described_class.restricted?(membership.reload)).to be(true)
      expect(described_class.restricted_tokens(account)).to eq([user.pubsub_token])
    end
  end

  describe 'patient data' do
    it "hides the patient's CPF, birth date and AI notes, keeping the health insurance and ERP id" do
      patient = { type: 'patient', id: 1, full_name: 'Maria Souza', 'e-mail': 'maria@example.com', cpf: '52998224725',
                  birth_date: '1990-03-01', info: 'Hipertenso', health_insurance: 'Unimed', patient_id_ERP: '123' }

      expect(masker.mask(patient)).to include(full_name: 'Maria S.', 'e-mail': 'm•••••@•••••', cpf: '•••••', birth_date: '•••••',
                                              info: '•••••', health_insurance: 'Unimed', patient_id_ERP: '123')
    end

    it 'keeps an `info` key outside a patient' do
      expect(masker.mask({ type: 'contact', info: 'x' })).to include(info: 'x')
    end
  end
end
