require 'rails_helper'

RSpec.describe 'Native Agenda appointments API', type: :request do
  let(:account) { create(:account, erp_enabled: true) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:headers) { agent.create_new_auth_token }
  let(:url) { "/api/v1/accounts/#{account.id}/appointments" }
  let(:unit) { create(:clinic_unit, account: account) }
  let(:professional) { create(:professional, account: account) }
  let!(:link) { create(:professional_unit, professional: professional, clinic_unit: unit) }
  let(:contact) { create(:contact, account: account) }
  let(:params) do
    { contact_id: contact.id, professional_id: professional.id, clinic_unit_id: unit.id, starts_at: '2026-12-21T09:00:00-03:00' }
  end

  before do
    travel_to Time.zone.parse('2026-12-18 12:00:00 UTC')
    link.schedules.create!(weekday: 1, starts_at: '08:00', ends_at: '12:00')
  end

  describe 'POST /appointments' do
    it 'books an appointment without a conversation' do
      post url, params: params, headers: headers, as: :json

      expect(response).to have_http_status(:ok)
      body = response.parsed_body['payload']
      expect(body).to include('status' => 'scheduled', 'starts_at' => '2026-12-21T09:00:00-03:00', 'ends_at' => '2026-12-21T09:30:00-03:00',
                              'conversation_id' => nil, 'created_via' => 'reception', 'mirrored' => false)
      expect(body['contact']).to eq('id' => contact.id, 'name' => contact.name, 'patient_id' => nil)
    end

    it 'books for a conversation by its display id' do
      conversation = create(:conversation, account: account)

      post url, params: params.except(:contact_id).merge(conversation_display_id: conversation.display_id), headers: headers, as: :json

      expect(response.parsed_body['payload']).to include('conversation_id' => conversation.display_id)
    end

    it 'refuses a time without the offset with a clear error' do
      post url, params: params.merge(starts_at: '2026-12-21 09:00'), headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body).to include('code' => 'time_without_offset')
      expect(response.parsed_body['error']).to include('starts_at', 'ISO 8601')
    end

    it 'refuses a taken time with the conflict code, and books it as a walk-in' do
      post url, params: params, headers: headers, as: :json
      post url, params: params, headers: headers, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['code']).to eq('conflict')

      post url, params: params.merge(walk_in: true), headers: headers, as: :json
      expect(response).to have_http_status(:ok)
      expect(account.appointments.count).to eq(2)
    end

    it 'answers 403 on the Free plan' do
      account.update!(erp_enabled: false)

      post url, params: params, headers: headers, as: :json

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body['code']).to eq('padrao_only')
      expect(account.appointments.count).to eq(0)
    end
  end

  describe 'member actions' do
    let(:appointment) do
      create(:appointment, :native, account: account, conversation: nil, contact: contact, professional: professional, clinic_unit: unit,
                                    scheduled_for: Time.zone.parse('2026-12-21 12:00:00 UTC'))
    end

    it 'confirms, marks the arrival and cancels with the reason' do
      post "#{url}/#{appointment.id}/confirm", headers: headers, as: :json
      expect(response.parsed_body['payload']['status']).to eq('confirmed')

      post "#{url}/#{appointment.id}/arrive", headers: headers, as: :json
      expect(response.parsed_body['payload']['arrived_at']).to be_present

      post "#{url}/#{appointment.id}/cancel", params: { reason: 'Desistiu' }, headers: headers, as: :json
      expect(response.parsed_body['payload']).to include('status' => 'canceled', 'cancel_reason' => 'Desistiu')
    end

    it 'reschedules to a new time' do
      post "#{url}/#{appointment.id}/reschedule", params: { starts_at: '2026-12-21T10:00:00-03:00' }, headers: headers, as: :json

      expect(response.parsed_body['payload']).to include('status' => 'rescheduled', 'starts_at' => '2026-12-21T10:00:00-03:00')
    end

    it 'edits an appointment' do
      patch "#{url}/#{appointment.id}", params: { notes: 'Jejum de 8h' }, headers: headers, as: :json

      expect(response).to have_http_status(:ok)
      expect(appointment.reload.notes).to eq('Jejum de 8h')
    end

    it "doesn't find an appointment mirrored from an ERP, even one the clinic used before migrating" do
      appointment.update!(erp_source: create(:erp_source), external_id: '99')

      post "#{url}/#{appointment.id}/confirm", headers: headers, as: :json

      expect(response).to have_http_status(:not_found)
      expect(appointment.reload.status).to eq('scheduled')
    end

    it "doesn't find an appointment reported by the n8n funnel sync" do
      appointment.update!(created_via: nil)

      post "#{url}/#{appointment.id}/confirm", headers: headers, as: :json

      expect(response).to have_http_status(:not_found)
    end

    it 'answers 403 on the Free plan' do
      account.update!(erp_enabled: false)

      post "#{url}/#{appointment.id}/confirm", headers: headers, as: :json

      expect(response).to have_http_status(:forbidden)
    end

    it "does not reach another account's appointment" do
      other = create(:appointment)

      post "#{url}/#{other.id}/confirm", headers: headers, as: :json

      expect(response).to have_http_status(:not_found)
    end
  end

  describe 'GET /appointments' do
    it 'lists the appointments of the period, also on the Free plan' do
      account.update!(erp_enabled: false)
      inside = create(:appointment, :native, account: account, scheduled_for: Time.zone.parse('2026-12-21 12:00:00 UTC'), professional: professional)
      create(:appointment, :native, account: account, scheduled_for: Time.zone.parse('2026-12-25 12:00:00 UTC'))
      create(:appointment, account: account, scheduled_for: Time.zone.parse('2026-12-21 13:00:00 UTC'), professional: professional)
      create(:appointment, :native, account: account, scheduled_for: Time.zone.parse('2026-12-21 14:00:00 UTC'), professional: professional,
                                    erp_source: create(:erp_source), external_id: '7')

      get url, params: { from: '2026-12-21T00:00:00-03:00', to: '2026-12-22T00:00:00-03:00', professional_id: professional.id },
               headers: headers, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['payload'].pluck('id')).to eq([inside.id])
    end
  end

  it 'leaves the sync endpoints open on the Free plan' do
    account.update!(erp_enabled: false)
    conversation = create(:conversation, account: account)
    admin = create(:user, account: account, role: :administrator)

    patch "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/appointments",
          params: { appointment: { scheduled_for: '2026-12-21T09:00:00-03:00' } }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(conversation.appointments.count).to eq(1)
  end
end
