require 'rails_helper'

RSpec.describe 'Account appointments API', type: :request do
  let(:erp) { create(:erp_source) }
  let(:account) { create(:account, funnel_enabled: true, erp_source: erp) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account, enable_auto_assignment: false) }
  let(:agendado) { create(:funnel_stage, name: 'Agendado') }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, funnel_stage: agendado) }
  let(:url) { "/api/v1/accounts/#{account.id}/appointments/pending_attendance" }

  def past_booking(attributes = {})
    create(:appointment, account: account, conversation: conversation, erp_source: erp,
                         external_id: "ag_#{SecureRandom.hex(3)}", scheduled_for: 2.hours.ago, **attributes)
  end

  describe 'GET /api/v1/accounts/:account_id/appointments/pending_attendance' do
    it 'lists only the open ERP bookings that already happened in the last 3 days' do
      due = past_booking(procedure_external_id: 'p_1', procedure_name: 'Consulta')
      past_booking(scheduled_for: 10.minutes.ago)
      past_booking(scheduled_for: 4.days.ago)
      past_booking(scheduled_for: 1.day.from_now)
      past_booking(status: :attended)
      past_booking(status: :canceled)
      past_booking(external_id: nil)
      create(:appointment, account: account, conversation: conversation, external_id: 'no_source', scheduled_for: 2.hours.ago)

      get url, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(response.parsed_body['payload'].pluck('id')).to eq([due.id])
      expect(response.parsed_body['payload'].first).to include(
        'conversation_id' => conversation.display_id, 'erp_source_id' => erp.id, 'external_id' => due.external_id,
        'procedure_external_id' => 'p_1', 'procedure_name' => 'Consulta', 'funnel_stage_name' => 'Agendado'
      )
      expect(response.parsed_body['meta']).to include('total' => 1, 'page' => 1)
    end

    it 'filters by erp_source_id' do
      other_erp = create(:erp_source)
      past_booking
      wanted = past_booking(erp_source: other_erp)

      get url, params: { erp_source_id: other_erp.id }, headers: admin.create_new_auth_token

      expect(response.parsed_body['payload'].pluck('id')).to eq([wanted.id])
    end

    it 'pages 100 at a time, oldest first' do
      oldest = past_booking(scheduled_for: 2.days.ago)
      create_list(:appointment, 100, account: account, conversation: conversation, erp_source: erp, scheduled_for: 1.hour.ago) do |appointment, i|
        appointment.update!(external_id: "bulk_#{i}")
      end

      get url, headers: admin.create_new_auth_token
      expect(response.parsed_body['payload'].size).to eq(100)
      expect(response.parsed_body['payload'].first['id']).to eq(oldest.id)
      expect(response.parsed_body['meta']['total']).to eq(101)

      get url, params: { page: 2 }, headers: admin.create_new_auth_token
      expect(response.parsed_body['payload'].size).to eq(1)
    end

    it 'does not show another account appointments' do
      other_account = create(:account, erp_source: erp)
      create(:appointment, account: other_account, conversation: create(:conversation, account: other_account),
                           erp_source: erp, external_id: 'other', scheduled_for: 2.hours.ago)

      get url, headers: admin.create_new_auth_token

      expect(response.parsed_body['payload']).to be_empty
    end

    it 'shows an agent only the bookings of their inboxes' do
      agent = create(:user, account: account, role: :agent)
      create(:inbox_member, user: agent, inbox: inbox)
      own = past_booking
      other_conversation = create(:conversation, account: account, inbox: create(:inbox, account: account))
      past_booking(conversation: other_conversation)

      get url, headers: agent.create_new_auth_token

      expect(response.parsed_body['payload'].pluck('id')).to eq([own.id])
    end

    it 'rejects a user of another account and an anonymous call' do
      outsider = create(:user, account: create(:account), role: :administrator)

      get url, headers: outsider.create_new_auth_token
      expect(response).to have_http_status(:unauthorized)

      get url
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'GET /api/v1/accounts/:account_id/appointments/pending_confirmation' do
    let(:confirmation_url) { "/api/v1/accounts/#{account.id}/appointments/pending_confirmation" }

    it 'lists the upcoming ERP bookings of the next 7 days that are not confirmed yet, soonest first' do
      later = past_booking(scheduled_for: 3.days.from_now)
      soon = past_booking(scheduled_for: 2.hours.from_now, status: :rescheduled)
      past_booking(scheduled_for: 1.day.from_now, status: :confirmed)
      past_booking(scheduled_for: 1.day.from_now, status: :canceled)
      past_booking(scheduled_for: 8.days.from_now)
      past_booking(scheduled_for: 2.hours.ago)
      past_booking(scheduled_for: 1.day.from_now, external_id: nil)

      get confirmation_url, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(response.parsed_body['payload'].pluck('id')).to eq([soon.id, later.id])
      expect(response.parsed_body['payload'].first).to include('status' => 'rescheduled', 'funnel_stage_name' => 'Agendado')
      expect(response.parsed_body['meta']).to include('total' => 2, 'page' => 1)
    end

    it 'filters by erp_source_id and shows an agent only the bookings of their inboxes' do
      other_erp = create(:erp_source)
      agent = create(:user, account: account, role: :agent)
      create(:inbox_member, user: agent, inbox: inbox)
      past_booking(scheduled_for: 1.day.from_now)
      wanted = past_booking(scheduled_for: 1.day.from_now, erp_source: other_erp)
      other_conversation = create(:conversation, account: account, inbox: create(:inbox, account: account))
      past_booking(scheduled_for: 1.day.from_now, erp_source: other_erp, conversation: other_conversation)

      get confirmation_url, params: { erp_source_id: other_erp.id }, headers: agent.create_new_auth_token

      expect(response.parsed_body['payload'].pluck('id')).to eq([wanted.id])
    end
  end
end
