require 'rails_helper'

RSpec.describe 'Professional login', type: :request do
  let(:account) { create(:account, erp_enabled: true, internal_onboarding_migrated: true, management_menu_enabled: true) }
  let(:unit) { create(:clinic_unit, account: account) }
  let(:professional) { create(:professional, account: account) }
  let(:colleague) { create(:professional, account: account) }
  let(:doctor) { create(:user, account: account, role: :professional) }
  let(:headers) { doctor.create_new_auth_token }
  let(:base) { "/api/v1/accounts/#{account.id}" }
  let(:patient_contact) { create(:contact, account: account) }
  let(:other_contact) { create(:contact, account: account) }
  let!(:patient) { create(:patient, account: account, contact: patient_contact, cpf: '52998224725', phone_number: '+5511988887777') }
  let!(:other_patient) { create(:patient, account: account, contact: other_contact) }
  let!(:mine) { native_appointment(professional, patient_contact, '2026-12-21T09:00:00-03:00') }
  let!(:theirs) { native_appointment(colleague, other_contact, '2026-12-21T10:00:00-03:00') }

  def native_appointment(owner, contact, starts_at)
    create(:appointment, :native, account: account, conversation: nil, contact: contact, professional: owner, clinic_unit: unit,
                                  scheduled_for: Time.zone.parse(starts_at), ends_at: Time.zone.parse(starts_at) + 30.minutes)
  end

  before do
    professional.update!(user: doctor)
    create(:professional_unit, professional: professional, clinic_unit: unit)
  end

  describe 'the rest of the account API' do
    it 'answers 403 to conversations, contacts, reports, the whole agenda and the patients list' do
      [
        "#{base}/conversations", "#{base}/contacts", "/api/v2/accounts/#{account.id}/reports/summary?type=account",
        "#{base}/agenda?from=2026-12-21&to=2026-12-21", "#{base}/patients", "#{base}/professionals", "#{base}/agents",
        "#{base}/appointments?from=2026-12-21T00:00:00-03:00&to=2026-12-22T00:00:00-03:00"
      ].each do |url|
        get url, headers: headers, as: :json

        expect(response).to have_http_status(:forbidden), url
      end
    end

    it 'keeps their own notification settings reachable for Meu perfil' do
      get "#{base}/notification_settings", headers: headers, as: :json

      expect(response).to have_http_status(:ok)
    end

    it 'does not let them book, reschedule or cancel' do
      post "#{base}/appointments", params: { contact_id: patient_contact.id }, headers: headers, as: :json
      expect(response).to have_http_status(:forbidden)

      post "#{base}/appointments/#{mine.id}/cancel", params: { reason: 'x' }, headers: headers, as: :json
      expect(response).to have_http_status(:forbidden)

      post "#{base}/appointments/#{mine.id}/reschedule", params: { starts_at: '2026-12-22T09:00:00-03:00' }, headers: headers, as: :json
      expect(response).to have_http_status(:forbidden)
      expect(mine.reload).to be_scheduled
    end
  end

  describe 'GET /my_agenda' do
    it "lists only the professional's own appointments of the day with the summary" do
      mine.update!(arrived_at: Time.zone.parse('2026-12-21T08:55:00-03:00'))

      get "#{base}/my_agenda", params: { date: '2026-12-21' }, headers: headers

      expect(response).to have_http_status(:ok)
      body = response.parsed_body
      expect(body['appointments'].pluck('id')).to eq([mine.id])
      expect(body['appointments'].first).to include('patient_id' => patient.id, 'arrived_at' => '2026-12-21T11:55:00Z', 'editable' => true)
      expect(body['summary']).to eq('scheduled' => 1, 'confirmed' => 0, 'attended' => 0, 'waiting' => 1)
      expect(body['professional']).to include('id' => professional.id, 'units' => [{ 'id' => unit.id, 'name' => unit.name }])
    end

    it 'is only for professional logins' do
      admin = create(:user, account: account, role: :administrator)

      get "#{base}/my_agenda", headers: admin.create_new_auth_token

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'status actions' do
    it 'confirms, attends and marks a no-show on their own appointments' do
      post "#{base}/appointments/#{mine.id}/confirm", headers: headers, as: :json
      expect(response).to have_http_status(:ok)
      expect(mine.reload).to be_confirmed

      post "#{base}/appointments/#{mine.id}/attend", headers: headers, as: :json
      expect(mine.reload).to be_attended

      post "#{base}/appointments/#{mine.id}/no_show", headers: headers, as: :json
      expect(mine.reload).to be_no_show
    end

    it "answers 403 on a colleague's appointment" do
      post "#{base}/appointments/#{theirs.id}/confirm", headers: headers, as: :json

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body['code']).to eq('not_own')
      expect(theirs.reload).to be_scheduled
    end
  end

  describe 'schedule blocks' do
    let(:block_params) do
      { clinic_unit_id: unit.id, professional_id: colleague.id, starts_at: '2026-12-21T16:00:00-03:00', ends_at: '2026-12-21T18:00:00-03:00' }
    end

    it 'blocks their own time, whatever professional is sent' do
      post "#{base}/schedule_blocks", params: block_params, headers: headers, as: :json

      expect(response).to have_http_status(:ok)
      expect(account.schedule_blocks.last.professional).to eq(professional)
    end

    it "unblocks only their own time, not a colleague's" do
      own = create_block(professional)
      other = create_block(colleague)

      delete "#{base}/schedule_blocks/#{other.id}", headers: headers, as: :json
      expect(response).to have_http_status(:forbidden)

      delete "#{base}/schedule_blocks/#{own.id}", headers: headers, as: :json
      expect(response).to have_http_status(:ok)
      expect(account.schedule_blocks.pluck(:id)).to eq([other.id])
    end

    def create_block(owner)
      account.schedule_blocks.create!(clinic_unit: unit, professional: owner, starts_at: Time.zone.parse('2026-12-21T16:00:00-03:00'),
                                      ends_at: Time.zone.parse('2026-12-21T18:00:00-03:00'))
    end
  end

  describe 'my patients' do
    it 'lists only the patients with an appointment with the professional' do
      get "#{base}/my_patients", headers: headers

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['payload'].pluck('id')).to eq([patient.id])
      expect(response.parsed_body['payload'].first).to include('last_appointment_at' => mine.scheduled_for.iso8601)
    end

    it 'opens their own patient unmasked, with the history with this professional only' do
      native_appointment(colleague, patient_contact, '2026-12-22T10:00:00-03:00')

      get "#{base}/my_patients/#{patient.id}", headers: headers

      body = response.parsed_body['payload']
      expect(body).to include('full_name' => patient.full_name, 'cpf' => '52998224725', 'phone_number' => '+5511988887777')
      expect(body['appointments'].pluck('id')).to eq([mine.id])
    end

    it "answers 404 on someone else's patient" do
      get "#{base}/my_patients/#{other_patient.id}", headers: headers

      expect(response).to have_http_status(:not_found)
    end
  end
end
