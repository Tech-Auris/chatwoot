require 'rails_helper'

# The native Agenda API as the Agenda Agent (n8n, with the account's AI user token) uses it.
RSpec.describe 'Agenda Agent API', type: :request do
  let(:account) { create(:account, erp_enabled: true) }
  let(:ai_user) { create(:user, account: account, role: :agent) }
  let(:headers) { ai_user.create_new_auth_token }
  let(:v1) { "/api/v1/accounts/#{account.id}" }
  let(:unit) { create(:clinic_unit, account: account, name: 'Centro', insurance_acceptance: 'listed') }
  let(:professional) { create(:professional, account: account, name: 'Dra. Ana') }
  let!(:link) { create(:professional_unit, professional: professional, clinic_unit: unit) }
  let(:procedure) { create(:clinic_procedure, clinic_unit: unit, duration_minutes: 30, price_state: 'amount', base_price_cents: 35_000) }
  let(:conversation) { create(:conversation, account: account) }
  let(:zone) { Time.find_zone('America/Sao_Paulo') }
  let(:booking) do
    { conversation_display_id: conversation.display_id, professional_id: professional.id, clinic_unit_id: unit.id,
      starts_at: '2026-12-21T09:00:00-03:00', clinic_procedure_id: procedure.id }
  end

  before do
    allow(Conversation).to receive(:ai_user_id).and_return(ai_user.id)
    travel_to Time.zone.parse('2026-12-18 12:00:00 UTC')
    link.schedules.create!(weekday: 1, starts_at: '08:00', ends_at: '12:00')
    create(:funnel_stage, name: 'Agendado')
    create(:funnel_stage, name: 'Reagendado')
    create(:funnel_stage, name: 'Confirmado')
  end

  def book(params = booking, key: nil)
    post "#{v1}/appointments", params: params, headers: key ? headers.merge('Idempotency-Key' => key) : headers, as: :json
  end

  describe 'GET /agenda/catalog' do
    it 'answers the units, professionals, procedures and insurers with the AurisChat ids' do
      insurer = create(:clinic_insurer, clinic_unit: unit, name: 'Saúde Mais')
      plan = create(:clinic_insurance_plan, clinic_insurer: insurer, name: 'Ouro')
      link.update!(insurers_scope: 'listed')
      link.replace_insurer_rules!([{ clinic_insurer_id: insurer.id }])
      link.prices.create!(clinic_procedure: procedure, price_state: 'amount', amount_cents: 40_000)
      create(:professional_unit, professional: create(:professional, account: account), clinic_unit: unit)

      get "#{v1}/agenda/catalog", headers: headers, as: :json

      expect(response).to have_http_status(:ok)
      body = response.parsed_body
      expect(body['timezone']).to eq('America/Sao_Paulo')
      expect(body['units'].sole).to include('id' => unit.id, 'name' => 'Centro', 'timezone' => 'America/Sao_Paulo')
      expect(body['professionals'].find { |item| item['id'] == professional.id }['units'].sole)
        .to include('clinic_unit_id' => unit.id, 'insurers_scope' => 'listed', 'insurer_ids' => [insurer.id],
                    'schedules' => [{ 'weekday' => 1, 'starts_at' => '08:00', 'ends_at' => '12:00' }])
      expect(body['procedures'].sole).to include('id' => procedure.id, 'ai_bookable' => true, 'base_price' => 350.0,
                                                 'professional_ids' => [professional.id])
      expect(body['insurers'].sole).to include('id' => insurer.id, 'plans' => [include('id' => plan.id, 'name' => 'Ouro')])
    end

    it 'filters by name, accents ignored' do
      create(:clinic_insurer, clinic_unit: unit, name: 'Saúde Mais')
      create(:clinic_insurer, clinic_unit: unit, name: 'Outro')

      get "#{v1}/agenda/catalog", params: { q: 'saude' }, headers: headers

      expect(response.parsed_body['insurers'].pluck('name')).to eq(['Saúde Mais'])
    end

    it 'answers 403 on the Free plan' do
      account.update!(erp_enabled: false)

      get "#{v1}/agenda/catalog", headers: headers, as: :json

      expect(response).to have_http_status(:forbidden)
    end
  end

  describe 'GET /agenda/slots' do
    it 'caps the answer for the AI and tells the period searched' do
      get "#{v1}/agenda/slots", params: { from: '2026-12-21', to: '2027-01-15', clinic_procedure_id: procedure.id }, headers: headers

      expect(response).to have_http_status(:ok)
      body = response.parsed_body
      expect(body['payload'].size).to eq(6 * 4)
      expect(body['payload'].first).to include('starts_at' => '2026-12-21T08:00:00-03:00', 'date' => '21/12/2026', 'weekday' => 'seg',
                                               'time' => '08:00', 'clinic_unit_name' => 'Centro',
                                               'price' => { 'state' => 'amount', 'amount' => 350.0 })
      expect(body['meta']).to include('searched_from' => '2026-12-21', 'searched_to' => '2027-01-15', 'truncated' => true, 'empty_reason' => nil)
    end

    it 'refuses a procedure the AI does not book' do
      procedure.update!(ai_bookable: false)

      get "#{v1}/agenda/slots", params: { from: '2026-12-21', to: '2026-12-21', clinic_procedure_id: procedure.id }, headers: headers

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['code']).to eq('procedure_not_ai_bookable')
    end

    it 'answers an empty list with the reason and the next date with a slot' do
      get "#{v1}/agenda/slots", params: { from: '2026-12-22', to: '2026-12-22' }, headers: headers

      expect(response.parsed_body['payload']).to eq([])
      expect(response.parsed_body['meta']).to include('empty_reason' => 'no_schedule', 'next_available_date' => '2026-12-28')
    end

    it 'asks for the insurer when the payer is the insurance' do
      get "#{v1}/agenda/slots", params: { from: '2026-12-21', to: '2026-12-21', payer: 'insurance' }, headers: headers

      expect(response.parsed_body['code']).to eq('insurer_required')
    end
  end

  describe 'POST /appointments' do
    it 'books as the AI, linked to the conversation, and moves the funnel to "Agendado"' do
      book(booking.merge(walk_in: true, created_via: 'reception'))

      expect(response).to have_http_status(:ok)
      body = response.parsed_body['payload']
      expect(body).to include('created_via' => 'ai', 'walk_in' => false, 'conversation_id' => conversation.display_id,
                              'date' => '21/12/2026', 'weekday' => 'seg', 'time' => '09:00', 'expected_amount' => 350.0)
      expect(conversation.reload.funnel_stage.name).to eq('Agendado')
    end

    it 'books once per Idempotency-Key and replays the same appointment' do
      book(key: 'abc')
      first = response.parsed_body['payload']['id']
      book(key: 'abc')

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body).to include('idempotent_replay' => true)
      expect(response.parsed_body['payload']['id']).to eq(first)
      expect(account.appointments.count).to eq(1)
    end

    it 'answers 409 request_in_progress while the same key is still running' do
      Redis::Alfred.set(format(Redis::Alfred::AGENDA_IDEMPOTENCY, account_id: account.id, action: 'create', key: Digest::SHA256.hexdigest('k1')),
                        'pending', ex: 60)

      book(key: 'k1')

      expect(response).to have_http_status(:conflict)
      expect(response.parsed_body['code']).to eq('request_in_progress')
      expect(account.appointments.count).to eq(0)
    end

    it 'frees the key when the booking is refused, so a corrected retry books' do
      book(booking.merge(starts_at: '2026-12-21 09:00'), key: 'k2')
      expect(response.parsed_body['code']).to eq('time_without_offset')

      book(key: 'k2')
      expect(response).to have_http_status(:ok)
    end

    it 'answers a taken time with 409 and up to 5 alternatives, the nearest first' do
      create(:appointment, :native, account: account, professional: professional, clinic_unit: unit, scheduled_for: zone.parse('2026-12-21 09:00'),
                                    ends_at: zone.parse('2026-12-21 09:30'))

      book(booking.merge(starts_at: '2026-12-21T09:00:00-03:00'))

      expect(response).to have_http_status(:conflict)
      body = response.parsed_body
      expect(body['code']).to eq('conflict')
      expect(body['alternatives'].pluck('time')).to eq(%w[08:30 09:30 08:00 10:00 10:30])
      expect(body['alternatives'].first).to include('professional_id' => professional.id, 'date' => '21/12/2026')
    end

    it 'answers outside the schedule with 409 and the next days when the day has nothing' do
      ScheduleBlock.create!(account: account, clinic_unit: unit, starts_at: zone.parse('2026-12-21 00:00'), ends_at: zone.parse('2026-12-22 00:00'))

      book

      expect(response).to have_http_status(:conflict)
      expect(response.parsed_body['code']).to eq('blocked')
      expect(response.parsed_body['alternatives'].pluck('date').uniq).to eq(['28/12/2026'])
    end

    it 'keeps the 422 for the screen' do
      create(:appointment, :native, account: account, professional: professional, clinic_unit: unit, scheduled_for: zone.parse('2026-12-21 09:00'),
                                    ends_at: zone.parse('2026-12-21 09:30'))
      reception = create(:user, account: account, role: :agent)

      post "#{v1}/appointments", params: booking, headers: reception.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body).not_to have_key('alternatives')
    end

    it 'refuses what the AI may not book' do
      procedure.update!(ai_bookable: false)
      book
      expect(response.parsed_body['code']).to eq('procedure_not_ai_bookable')

      procedure.update!(ai_bookable: true)
      insurer = create(:clinic_insurer, clinic_unit: unit)
      book(booking.merge(clinic_insurer_id: insurer.id))
      expect(response.parsed_body['code']).to eq('insurer_not_accepted')

      book(booking.merge(payer: 'insurance'))
      expect(response.parsed_body['code']).to eq('insurer_required')

      unit.update!(min_booking_notice_minutes: 4 * 24 * 60)
      book
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['code']).to eq('too_soon')
      expect(account.appointments.count).to eq(0)
    end

    it 'refuses a second open appointment of the patient the same day, unless allowed' do
      book
      book(booking.merge(starts_at: '2026-12-21T10:00:00-03:00'))

      expect(response).to have_http_status(:conflict)
      expect(response.parsed_body['code']).to eq('patient_already_booked')
      expect(response.parsed_body['appointment']).to include('time' => '09:00')

      book(booking.merge(starts_at: '2026-12-21T10:00:00-03:00', allow_duplicate: true))
      expect(response).to have_http_status(:ok)
    end

    it 'books for someone else of the conversation by the patient' do
      child = create(:patient, account: account, full_name: 'Filho')

      book(booking.merge(patient_id: child.id))

      body = response.parsed_body['payload']
      expect(body['conversation_id']).to eq(conversation.display_id)
      expect(body['contact']).to include('name' => 'Filho', 'patient_id' => child.id)
    end
  end

  describe 'GET /appointments for a patient' do
    it 'lists the open appointments of the conversation contact from today on, without a period' do
      contact = conversation.contact
      upcoming = create(:appointment, :native, account: account, conversation: conversation, contact: contact, scheduled_for: 3.days.from_now)
      create(:appointment, :native, account: account, conversation: conversation, contact: contact, scheduled_for: 5.days.from_now, status: :canceled)
      create(:appointment, :native, account: account, conversation: conversation, contact: contact, scheduled_for: 2.days.ago)
      create(:appointment, :native, account: account, scheduled_for: 3.days.from_now)

      get "#{v1}/appointments", params: { conversation_display_id: conversation.display_id, status: 'open' }, headers: headers

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['payload'].pluck('id')).to eq([upcoming.id])
      expect(response.parsed_body['payload'].first).to include('editable' => true)

      get "#{v1}/appointments", params: { contact_id: contact.id, from: '2026-12-01', to: '2026-12-31' }, headers: headers
      expect(response.parsed_body['payload'].size).to eq(3)
    end
  end

  describe 'changes' do
    let(:appointment) do
      book
      account.appointments.find(response.parsed_body['payload']['id'])
    end

    it 'reschedules in place, once per key, and moves the funnel to "Reagendado"' do
      url = "#{v1}/appointments/#{appointment.id}/reschedule"
      2.times { post url, params: { starts_at: '2026-12-21T10:00:00-03:00' }, headers: headers.merge('Idempotency-Key' => 'r1'), as: :json }

      expect(response.parsed_body).to include('idempotent_replay' => true)
      expect(response.parsed_body['payload']).to include('id' => appointment.id, 'status' => 'rescheduled', 'time' => '10:00')
      expect(account.appointments.count).to eq(1)
      expect(conversation.reload.funnel_stage.name).to eq('Reagendado')
    end

    it 'answers a reschedule to a taken time with 409 and keeps the original time' do
      create(:appointment, :native, account: account, professional: professional, clinic_unit: unit, scheduled_for: zone.parse('2026-12-21 10:00'),
                                    ends_at: zone.parse('2026-12-21 10:30'))

      post "#{v1}/appointments/#{appointment.id}/reschedule", params: { starts_at: '2026-12-21T10:00:00-03:00' }, headers: headers, as: :json

      expect(response).to have_http_status(:conflict)
      expect(response.parsed_body['alternatives']).to be_present
      expect(appointment.reload.scheduled_for).to eq(zone.parse('2026-12-21 09:00'))
    end

    it 'cancels with the default reason, idempotently, and refuses to reschedule or confirm it after' do
      2.times { post "#{v1}/appointments/#{appointment.id}/cancel", headers: headers, as: :json }

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['payload']).to include('status' => 'canceled', 'cancel_reason' => 'Cancelado pelo paciente pela conversa')

      post "#{v1}/appointments/#{appointment.id}/reschedule", params: { starts_at: '2026-12-21T10:00:00-03:00' }, headers: headers, as: :json
      expect(response.parsed_body['code']).to eq('appointment_closed')

      post "#{v1}/appointments/#{appointment.id}/confirm", headers: headers, as: :json
      expect(response.parsed_body['code']).to eq('appointment_closed')
    end

    it 'confirms idempotently, moving the funnel once' do
      post "#{v1}/appointments/#{appointment.id}/confirm", headers: headers, as: :json
      expect(conversation.reload.funnel_stage.name).to eq('Confirmado')
      conversation.update!(funnel_stage: FunnelStage.find_by(name: 'Agendado'))

      post "#{v1}/appointments/#{appointment.id}/confirm", headers: headers, as: :json

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['payload']['status']).to eq('confirmed')
      expect(conversation.reload.funnel_stage.name).to eq('Agendado')
    end
  end

  describe 'native ERP guard on the n8n sync blocks' do
    let(:admin) { create(:user, account: account, role: :administrator) }

    before { account.update!(erp_source: ErpSource.find_by(name: ErpSource::NATIVE_NAME) || create(:erp_source, name: ErpSource::NATIVE_NAME)) }

    it 'refuses the appointment block on the funnel move and on conversations/:id/appointments, but moves the stage alone' do
      post "#{v1}/funnel/move", params: { conversation_id: conversation.display_id, stage: 'Agendado',
                                          appointment: { scheduled_for: '2026-12-21T09:00:00-03:00' } },
                                headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to include('/appointments')

      patch "#{v1}/conversations/#{conversation.display_id}/appointments",
            params: { appointment: { scheduled_for: '2026-12-21T09:00:00-03:00' } }, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unprocessable_entity)
      expect(conversation.appointments.count).to eq(0)

      post "#{v1}/funnel/move", params: { conversation_id: conversation.display_id, stage: 'Agendado' }, headers: admin.create_new_auth_token,
                                as: :json
      expect(response).to have_http_status(:ok)
      expect(conversation.reload.funnel_stage.name).to eq('Agendado')
    end
  end
end
