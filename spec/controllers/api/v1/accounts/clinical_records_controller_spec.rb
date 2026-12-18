require 'rails_helper'

RSpec.describe 'Electronic medical record API', type: :request do
  let(:account) { create(:account, erp_enabled: true, internal_onboarding_migrated: true, management_menu_enabled: true) }
  let(:base) { "/api/v1/accounts/#{account.id}" }
  let(:professional) { create(:professional, account: account, name: 'Dra. Ana') }
  let(:colleague) { create(:professional, account: account, name: 'Dr. Bruno') }
  let(:doctor) { create(:user, account: account, role: :professional) }
  let(:headers) { doctor.create_new_auth_token }
  let(:contact) { create(:contact, account: account) }
  let!(:patient) { create(:patient, account: account, contact: contact, full_name: 'Maria Souza') }
  let!(:stranger) { create(:patient, account: account, contact: create(:contact, account: account)) }
  let!(:appointment) { create(:appointment, account: account, conversation: nil, contact: contact, professional: professional) }
  let!(:template) do
    create(:clinical_form_template, account: account, name: 'Anamnese geral',
                                    fields: [{ 'key' => 'complaint', 'label' => 'Queixa', 'type' => 'text' }])
  end

  before { professional.update!(user: doctor) }

  def create_draft(patient_id = patient.id)
    post "#{base}/clinical_records", params: { patient_id: patient_id, template_id: template.id, appointment_id: appointment.id },
                                     headers: headers, as: :json
    response.parsed_body['payload']
  end

  describe 'writing an entry' do
    it 'creates a draft from the template, saves it and finalizes it' do
      draft = create_draft
      expect(response).to have_http_status(:ok)
      expect(draft).to include('status' => 'draft', 'title' => 'Anamnese geral', 'own' => true, 'appointment_id' => appointment.id)

      patch "#{base}/clinical_records/#{draft['id']}",
            params: { data: { answers: { complaint: 'Dor de cabeça' }, diagnoses: [{ code: 'r51', description: 'Cefaleia' }] } },
            headers: headers, as: :json
      expect(response.parsed_body['payload']).to include('answers' => { 'complaint' => 'Dor de cabeça' },
                                                         'diagnoses' => [{ 'code' => 'R51', 'description' => 'Cefaleia' }])

      post "#{base}/clinical_records/#{draft['id']}/finalize", headers: headers, as: :json
      expect(response.parsed_body['payload']['status']).to eq('finalized')

      patch "#{base}/clinical_records/#{draft['id']}", params: { data: { answers: { complaint: 'x' } } }, headers: headers, as: :json
      expect(response).to have_http_status(:not_found)
      delete "#{base}/clinical_records/#{draft['id']}", headers: headers, as: :json
      expect(response).to have_http_status(:not_found)
    end

    it 'fills the variables of a text template' do
      certificate = create(:clinical_form_template, account: account, kind: 'certificate', fields: [],
                                                    body: 'Atesto que {{paciente}} foi atendida por {{profissional}}.')

      post "#{base}/clinical_records", params: { patient_id: patient.id, template_id: certificate.id }, headers: headers, as: :json

      expect(response.parsed_body['payload']['text']).to eq('Atesto que Maria Souza foi atendida por Dra. Ana.')
    end

    it 'corrects a finalized entry only with an addendum, with author and date' do
      record = create(:clinical_record, account: account, patient: patient, professional: colleague)
      record.finalize!

      post "#{base}/clinical_records/#{record.id}/addendum", params: { content: 'Alergia a dipirona' }, headers: headers, as: :json

      addendum = response.parsed_body['payload']['addenda'].first
      expect(addendum).to include('content' => 'Alergia a dipirona', 'professional_name' => 'Dra. Ana')
      expect(addendum['created_at']).to be_present
    end

    it "does not touch a colleague's draft" do
      record = create(:clinical_record, account: account, patient: patient, professional: colleague)

      patch "#{base}/clinical_records/#{record.id}", params: { data: { answers: { complaint: 'x' } } }, headers: headers, as: :json

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'reading the record' do
    it "lists the finalized entries and the professional's own drafts and logs the opening" do
      finalized = create(:clinical_record, account: account, patient: patient, professional: colleague)
      finalized.finalize!
      create(:clinical_record, account: account, patient: patient, professional: colleague)
      own_draft = create(:clinical_record, account: account, patient: patient, professional: professional)

      get "#{base}/clinical_records", params: { patient_id: patient.id }, headers: headers

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['payload'].pluck('id')).to contain_exactly(finalized.id, own_draft.id)
      expect(response.parsed_body['templates'].pluck('id')).to eq([template.id])
      log = ActivityLog.find_by(auditable_type: 'Patient', auditable_id: patient.id, action: 'view')
      expect(log).to have_attributes(actor_id: doctor.id, auditable_label: 'Maria Souza')
    end

    it 'does not open a patient the professional never saw' do
      get "#{base}/clinical_records", params: { patient_id: stranger.id }, headers: headers
      expect(response).to have_http_status(:not_found)

      create_draft(stranger.id)
      expect(response).to have_http_status(:not_found)
    end

    it 'opens every patient when the clinic allows it' do
      professional.update!(sees_all_medical_records: true)

      get "#{base}/clinical_records", params: { patient_id: stranger.id }, headers: headers

      expect(response).to have_http_status(:ok)
    end

    it 'is closed to the reception, managers and administrators' do
      %i[agent manager administrator].each do |role|
        member = create(:user, account: account, role: role)

        get "#{base}/clinical_records", params: { patient_id: patient.id }, headers: member.create_new_auth_token

        expect(response).to have_http_status(:forbidden), role.to_s
      end
    end

    it 'is closed on the Free plan' do
      account.update!(erp_enabled: false)

      get "#{base}/clinical_records", params: { patient_id: patient.id }, headers: headers

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'GET /medical_records (reception)' do
    let(:agent) { create(:user, account: account, role: :agent) }

    it 'tells which patients have finalized entries, without the clinical content' do
      record = create(:clinical_record, account: account, patient: patient, professional: professional)
      record.finalize!
      create(:clinical_record, account: account, patient: patient, professional: professional)

      get "#{base}/medical_records", headers: agent.create_new_auth_token

      expect(response).to have_http_status(:ok)
      payload = response.parsed_body['payload']
      expect(payload.size).to eq(1)
      expect(payload.first.keys).to contain_exactly('id', 'finalized_at', 'professional_name', 'patient')
      expect(response.body).not_to include('Dor de cabeça')
    end

    it 'keeps only the entries of one patient with patient_id' do
      [patient, stranger].each { |owner| create(:clinical_record, account: account, patient: owner, professional: professional).finalize! }

      get "#{base}/medical_records", params: { patient_id: patient.id }, headers: agent.create_new_auth_token

      expect(response.parsed_body['payload'].map { |item| item['patient']['id'] }).to eq([patient.id])
    end

    it 'is closed to the professional login' do
      get "#{base}/medical_records", headers: headers

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'templates' do
    let(:admin) { create(:user, account: account, role: :administrator) }
    let(:agent) { create(:user, account: account, role: :agent) }

    it 'lets an administrator create a form template and an agent only read them' do
      params = { name: 'Evolução', kind: 'evolution',
                 fields: [{ label: 'Dor', type: 'scale' }, { label: 'Lado', type: 'choice', options: %w[Esquerdo Direito] }] }

      post "#{base}/clinical_form_templates", params: params, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['payload']['fields'].pluck('key')).to eq(%w[field_1 field_2])

      post "#{base}/clinical_form_templates", params: params, headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unauthorized)
      get "#{base}/clinical_form_templates", headers: agent.create_new_auth_token
      expect(response).to have_http_status(:ok)
    end

    it 'refuses a choice without options' do
      post "#{base}/clinical_form_templates", params: { name: 'X', kind: 'anamnesis', fields: [{ label: 'Lado', type: 'choice' }] },
                                              headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
    end
  end
end
