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
      expect(response.parsed_body['payload']).to include('full_name' => 'Maria S.', 'cpf' => '•••••')

      patch "#{base_url}/#{patient.id}", params: { cpf: '' }, headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:forbidden)

      patch "#{base_url}/#{patient.id}", params: { health_insurance: 'Amil' }, headers: agent.create_new_auth_token, as: :json
      expect(patient.reload).to have_attributes(health_insurance: 'Amil', cpf: '52998224725')
    end
  end
end
