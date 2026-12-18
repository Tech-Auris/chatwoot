require 'rails_helper'

RSpec.describe 'Patients API', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:contact) { create(:contact, account: account) }
  let(:base_url) { "/api/v1/accounts/#{account.id}/patients" }

  it 'returns unauthorized without a user' do
    get base_url
    expect(response).to have_http_status(:unauthorized)
  end

  it "lists the contact's patients" do
    patient = create(:patient, account: account, contact: contact)
    create(:patient, account: account)

    get base_url, params: { contact_id: contact.id }, headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body['payload'].pluck('id')).to eq([patient.id])
  end

  it 'finds a patient by the whole CPF or by the name' do
    patient = create(:patient, account: account, full_name: 'Maria Souza', cpf: '52998224725')
    create(:patient, account: account, full_name: 'João')

    get base_url, params: { q: '529.982.247-25' }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['payload'].pluck('id')).to eq([patient.id])

    get base_url, params: { q: 'souza' }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['payload'].pluck('id')).to eq([patient.id])
  end

  it 'finds a patient by the whole phone, e-mail or ERP id' do
    patient = create(:patient, account: account, phone_number: '+5511999998888', email: 'maria@example.com', patient_id_erp: 'A-77')
    create(:patient, account: account, phone_number: '+5511988887777')

    ['11 99999-8888', 'Maria@Example.com', 'A-77'].each do |query|
      get base_url, params: { q: query }, headers: admin.create_new_auth_token, as: :json
      expect(response.parsed_body['payload'].pluck('id')).to eq([patient.id]), query
    end

    get base_url, params: { q: '9999' }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['payload']).to be_empty
  end

  it 'filters by health insurance, contact link and birthday month, a page at a time' do
    linked = create(:patient, account: account, contact: contact, full_name: 'Ana', health_insurance: 'Unimed', birth_date: '1990-03-10')
    unlinked = create(:patient, account: account, full_name: 'Bruno', health_insurance: 'Amil', birth_date: '1985-07-02')
    create(:patient, account: account, full_name: 'Carla')

    get base_url, params: { health_insurance: 'Unimed' }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['payload'].pluck('id')).to eq([linked.id])
    expect(response.parsed_body['meta']).to include('count' => 1, 'health_insurances' => %w[Amil Unimed])
    expect(response.parsed_body['payload'].first['contact']).to include('id' => contact.id, 'name' => contact.name)

    get base_url, params: { link: 'unlinked', birthday_month: 7 }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['payload'].pluck('id')).to eq([unlinked.id])

    get base_url, params: { per_page: 2, page: 2 }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['payload'].pluck('full_name')).to eq(['Carla'])
    expect(response.parsed_body['meta']).to include('count' => 3, 'current_page' => 2)
  end

  it "closes the list to a member without Prontuário › Pacientes, but keeps the contact's patients" do
    agent = create(:user, account: account, role: :agent)
    profile = create(:access_profile, account: account, base_role: :agent, permissions: { 'module.patients' => false })
    account.account_users.find_by(user: agent).update!(access_profile: profile)

    get base_url, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized)

    get base_url, params: { contact_id: contact.id }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:success)
  end

  it 'creates a patient linked to a contact, or without one' do
    params = { contact_id: contact.id, full_name: 'Ana', 'e-mail': 'Ana@Example.com', patient_id_ERP: 'X-1', cpf: '529.982.247-25',
               birth_date: '01/03/2015', health_insurance: 'Unimed' }
    post base_url, params: params,
                   headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(response.parsed_body['payload']).to include('contact_id' => contact.id, 'cpf' => '52998224725', 'birth_date' => '2015-03-01',
                                                       'e-mail' => 'ana@example.com', 'patient_id_ERP' => 'X-1')

    post base_url, params: { full_name: 'Sem WhatsApp' }, headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['payload']['contact_id']).to be_nil
  end

  it 'creates the patient of a contact without a name, which the screens show as the contact' do
    contact.update!(name: 'Loja da Gabi')

    post base_url, params: { contact_id: contact.id, full_name: '' }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(response.parsed_body['payload']).to include('full_name' => nil, 'display_name' => 'Loja da Gabi')

    post base_url, params: { full_name: '' }, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'refuses a second patient for the same contact' do
    create(:patient, account: account, contact: contact)

    post base_url, params: { contact_id: contact.id, full_name: 'Outro' }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['attributes']).to eq(['contact_id'])
  end

  it 'refuses an invalid CPF' do
    patient = create(:patient, account: account)

    patch "#{base_url}/#{patient.id}", params: { cpf: '111.222.333-44' }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['attributes']).to eq(['cpf'])
  end

  it 'deletes a patient' do
    patient = create(:patient, account: account)

    delete "#{base_url}/#{patient.id}", headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(Patient.exists?(patient.id)).to be(false)
  end

  it "does not reach another account's patient" do
    patient = create(:patient)

    get "#{base_url}/#{patient.id}", headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:not_found)
  end

  context 'with a member without access to the patient data' do
    let(:agent) { create(:user, account: account, role: :agent) }

    before { allow(Contacts::PiiMasker).to receive(:restricted?).and_return(true) }

    it 'masks the patient data and only changes the health insurance' do
      patient = create(:patient, account: account, full_name: 'Maria Souza', cpf: '52998224725')

      get "#{base_url}/#{patient.id}", headers: agent.create_new_auth_token, as: :json
      expect(response.parsed_body['payload']).to include('full_name' => 'Maria S.', 'display_name' => 'Maria S.', 'cpf' => '•••••')

      patch "#{base_url}/#{patient.id}", params: { cpf: '' }, headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:forbidden)

      patch "#{base_url}/#{patient.id}", params: { health_insurance: 'Amil' }, headers: agent.create_new_auth_token, as: :json
      expect(patient.reload).to have_attributes(health_insurance: 'Amil', cpf: '52998224725')
    end
  end

  context 'with the Prontuário Auris (Padrão plan)' do
    before { account.update!(erp_enabled: true) }

    it 'takes the medical record fields and answers 409 with the patient that holds a repeated CPF' do
      holder = create(:patient, account: account, contact: contact, cpf: '52998224725')

      post base_url, params: { full_name: 'Ana', sex: 'female', city: 'Santos', alerts: 'Alergia a dipirona' },
                     headers: admin.create_new_auth_token, as: :json
      expect(response.parsed_body['payload']).to include('sex' => 'female', 'city' => 'Santos', 'alerts' => 'Alergia a dipirona',
                                                         'record_number' => 2)

      post base_url, params: { full_name: 'Outra', cpf: '529.982.247-25' }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:conflict)
      expect(response.parsed_body).to include('patient_id' => holder.id, 'contact_id' => contact.id)
    end

    it 'merges two patients into the one with the oldest record' do
      older = create(:patient, account: account, full_name: 'Maria')
      newer = create(:patient, account: account, full_name: 'Maria S', cpf: '52998224725')

      post "#{base_url}/#{newer.id}/merge", params: { other_id: older.id }, headers: admin.create_new_auth_token, as: :json

      expect(response.parsed_body['payload']).to include('id' => older.id, 'cpf' => '52998224725')
      expect(Patient.exists?(newer.id)).to be(false)
    end

    it 'does not delete a patient with appointments' do
      conversation = create(:conversation, account: account, contact: contact)
      patient = create(:patient, account: account, contact: contact)
      create(:appointment, account: account, conversation: conversation)

      delete "#{base_url}/#{patient.id}", headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(Patient.exists?(patient.id)).to be(true)
    end

    it "manages the patient's insurance cards" do
      patient = create(:patient, account: account)
      insurer = create(:clinic_insurer, clinic_unit: create(:clinic_unit, account: account))
      plan = create(:clinic_insurance_plan, clinic_insurer: insurer)

      post "#{base_url}/#{patient.id}/insurances", params: { insurer_id: insurer.id, insurance_plan_id: plan.id, card_number: '123456',
                                                             card_valid_until: '2020-01-31', holder_name: 'Ana Souza', primary: true },
                                                   headers: admin.create_new_auth_token, as: :json
      card = response.parsed_body['payload']
      expect(card).to include('insurer_name' => insurer.name, 'insurance_plan_name' => plan.name, 'expired' => true, 'primary' => true,
                              'holder_name' => 'Ana Souza')

      patch "#{base_url}/#{patient.id}/insurances/#{card['id']}", params: { card_number: '654321' }, headers: admin.create_new_auth_token, as: :json
      get "#{base_url}/#{patient.id}/insurances", headers: admin.create_new_auth_token, as: :json
      expect(response.parsed_body['payload'].pluck('card_number')).to eq(['654321'])
      plans = [{ 'id' => plan.id, 'name' => plan.name }]
      expect(response.parsed_body['meta']['insurers']).to contain_exactly(include('id' => insurer.id, 'plans' => plans))

      delete "#{base_url}/#{patient.id}/insurances/#{card['id']}", headers: admin.create_new_auth_token, as: :json
      expect(patient.insurances.reload).to be_empty
    end

    it 'shows the insurance card number unmasked to a member without access to the patient data' do
      agent = create(:user, account: account, role: :agent)
      allow(Contacts::PiiMasker).to receive(:restricted?).and_return(true)
      patient = create(:patient, account: account)
      insurer = create(:clinic_insurer, clinic_unit: create(:clinic_unit, account: account))
      patient.insurances.create!(insurer: insurer, card_number: '123456', holder_name: 'Ana Souza')

      get "#{base_url}/#{patient.id}/insurances", headers: agent.create_new_auth_token, as: :json
      expect(response.parsed_body['payload']).to contain_exactly(include('card_number' => '123456', 'holder_name' => 'Ana Souza'))
    end

    it 'masks the new sensitive fields and keeps them from a member without access to the patient data' do
      agent = create(:user, account: account, role: :agent)
      allow(Contacts::PiiMasker).to receive(:restricted?).and_return(true)
      patient = create(:patient, account: account, social_name: 'Mari', street: 'Rua A', alerts: 'Alergia')

      get "#{base_url}/#{patient.id}", headers: agent.create_new_auth_token, as: :json
      expect(response.parsed_body['payload']).to include('social_name' => '•••••', 'street' => '•••••', 'alerts' => '•••••')

      patch "#{base_url}/#{patient.id}", params: { alerts: '' }, headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:forbidden)
    end
  end

  context 'with the Free plan' do
    it 'keeps the CPF repeatable, ignores the medical record fields and refuses merge and cards' do
      create(:patient, account: account, cpf: '52998224725')

      post base_url, params: { full_name: 'Ana', cpf: '52998224725', city: 'Santos' }, headers: admin.create_new_auth_token, as: :json
      expect(response.parsed_body['payload']).to include('cpf' => '52998224725', 'city' => nil, 'record_number' => nil)

      patient = Patient.last
      post "#{base_url}/#{patient.id}/merge", params: { other_id: patient.id }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:forbidden)

      get "#{base_url}/#{patient.id}/insurances", headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:forbidden)
    end
  end
end
