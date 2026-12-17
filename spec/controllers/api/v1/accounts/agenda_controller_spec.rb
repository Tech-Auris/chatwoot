require 'rails_helper'

RSpec.describe 'Agenda API', type: :request do
  let(:erp) { create(:erp_source) }
  let(:account) { create(:account, erp_source: erp, management_menu_enabled: true) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/agenda" }
  let(:appointment) do
    { id: '10', starts_at: '2026-11-24T09:00:00-03:00', ends_at: '2026-11-24T09:30:00-03:00', patient_name: 'Paciente Teste',
      professional_id: '7', professional_name: 'Dra. Ana', procedure_name: 'Consulta', status: 'confirmed' }
  end
  let(:fake_source) do
    Class.new(Agenda::Source) do
      def professionals = [{ id: '7', name: 'Dra. Ana' }]
    end
  end

  before do
    stub_const('FakeAgendaSource', fake_source)
    stub_const('Agenda::Source::SOURCES', { erp.id => 'FakeAgendaSource' })
  end

  context 'when the account has an integration with its ERP' do
    before { create(:account_integration, account: account, erp_source: erp) }

    it 'returns the professionals and the appointments of the period' do
      allow_any_instance_of(FakeAgendaSource).to receive(:appointments).with(Date.new(2026, 11, 24), Date.new(2026, 11, 30)).and_return([appointment]) # rubocop:disable RSpec/AnyInstance

      get url, params: { from: '2026-11-24', to: '2026-11-30' }, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      body = response.parsed_body
      expect(body['professionals']).to eq([{ 'id' => '7', 'name' => 'Dra. Ana' }])
      expect(body['appointments']).to eq([appointment.merge(auris_conversation_id: nil).stringify_keys])
      expect(body.slice('from', 'to', 'complete')).to eq('from' => '2026-11-24', 'to' => '2026-11-30', 'complete' => true)
    end

    it 'links the appointments the AI booked to the patient conversation' do
      second = appointment.merge(id: '11')
      allow_any_instance_of(FakeAgendaSource).to receive(:appointments).and_return([appointment, second]) # rubocop:disable RSpec/AnyInstance
      conversation = create(:conversation, account: account)
      create(:appointment, account: account, conversation: conversation, contact: conversation.contact, erp_source: erp, external_id: '10')
      # The same id in another ERP or another account is not this booking.
      create(:appointment, account: account, erp_source: create(:erp_source), external_id: '11')
      create(:appointment, erp_source: erp, external_id: '11')

      get url, params: { from: '2026-11-24', to: '2026-11-24' }, headers: agent.create_new_auth_token, as: :json

      expect(response.parsed_body['appointments'].pluck('id', 'auris_conversation_id')).to eq([['10', conversation.display_id], ['11', nil]])
    end

    it 'refuses a period longer than a week' do
      get url, params: { from: '2026-11-24', to: '2026-12-01' }, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'refuses an invalid date' do
      get url, params: { from: 'amanhã', to: '2026-11-24' }, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'answers 502 with the reason when the ERP fails' do
      allow_any_instance_of(FakeAgendaSource).to receive(:appointments).and_raise(Agenda::Source::Error, 'token inválido') # rubocop:disable RSpec/AnyInstance

      get url, params: { from: '2026-11-24', to: '2026-11-24' }, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:bad_gateway)
      expect(response.parsed_body['error']).to include('token inválido')
    end

    it 'flags the account as having an agenda' do
      get "/api/v1/accounts/#{account.id}", headers: create(:user, account: account, role: :administrator).create_new_auth_token, as: :json

      expect(response.parsed_body['agenda_enabled']).to be(true)
    end
  end

  it 'answers 404 and hides the menu while the Gestão menu is not released for the account' do
    create(:account_integration, account: account, erp_source: erp)
    account.update!(management_menu_enabled: false)

    get url, params: { from: '2026-11-24', to: '2026-11-24' }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:not_found)
    expect(Agenda::Source.available?(account)).to be(false)
  end

  context 'when the account has no ERP or calendar the screen can read' do
    let(:conversation) { create(:conversation, account: account) }

    before do
      create(:appointment, account: account, conversation: conversation, contact: conversation.contact, erp_source: erp, external_id: '10',
                           scheduled_for: Time.zone.parse('2026-11-24T12:00:00Z'), professional_external_id: '7', professional_name: 'Dra. Ana',
                           procedure_name: 'Consulta', status: :confirmed)
      # Outside the period, and in another account.
      create(:appointment, account: account, scheduled_for: Time.zone.parse('2026-11-26T12:00:00Z'))
      create(:appointment, scheduled_for: Time.zone.parse('2026-11-24T12:00:00Z'))
    end

    it 'shows the appointments the AI booked, from our table' do
      get url, params: { from: '2026-11-24', to: '2026-11-24' }, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:ok)
      body = response.parsed_body
      expect(body['appointments'].size).to eq(1)
      expect(body['appointments'].first).to include(
        'starts_at' => '2026-11-24T12:00:00Z', 'patient_name' => conversation.contact.name, 'professional_id' => '7',
        'professional_name' => 'Dra. Ana', 'procedure_name' => 'Consulta', 'status' => 'confirmed', 'auris_conversation_id' => conversation.display_id
      )
      expect(body['professionals']).to include({ 'id' => '7', 'name' => 'Dra. Ana' })
    end

    it 'shows them also when the account ERP has no agenda source' do
      other = create(:erp_source)
      account.update!(erp_source: other)
      create(:account_integration, account: account, erp_source: other)

      get url, params: { from: '2026-11-24', to: '2026-11-24' }, headers: agent.create_new_auth_token, as: :json

      expect(response.parsed_body['appointments'].size).to eq(1)
      expect(Agenda::Source.available?(account)).to be(true)
    end
  end

  context 'when the account is on the Padrão plan' do
    let(:unit) { create(:clinic_unit, account: account, name: 'Centro') }
    let(:professional) { create(:professional, account: account, name: 'Dra. Bia') }
    let!(:native) do
      create(:professional_unit, professional: professional, clinic_unit: unit)
      create(:appointment, account: account, conversation: nil, contact: create(:contact, account: account), professional: professional,
                           professional_name: 'Dra. Bia', clinic_unit: unit, created_via: :reception,
                           scheduled_for: Time.zone.parse('2026-11-24T13:00:00Z'), ends_at: Time.zone.parse('2026-11-24T13:40:00Z'))
    end

    before do
      account.update!(erp_enabled: true)
      ScheduleBlock.create!(account: account, clinic_unit: unit, starts_at: Time.zone.parse('2026-11-24T15:00:00Z'),
                            ends_at: Time.zone.parse('2026-11-24T16:00:00Z'), reason: 'Reunião')
    end

    it 'adds the units, the professionals, the blocks and what the Agenda can edit to the agenda of our table' do
      mirrored = create(:appointment, account: account, erp_source: erp, external_id: '10', scheduled_for: Time.zone.parse('2026-11-24T12:00:00Z'))

      get url, params: { from: '2026-11-24', to: '2026-11-24' }, headers: agent.create_new_auth_token, as: :json

      body = response.parsed_body
      expect(body['units']).to eq([{ 'id' => unit.id, 'name' => 'Centro', 'timezone' => 'America/Sao_Paulo' }])
      expect(body['professionals']).to include({ 'id' => professional.id.to_s, 'name' => 'Dra. Bia', 'clinic_unit_ids' => [unit.id] })
      expect(body['blocks'].sole).to include('reason' => 'Reunião', 'clinic_unit_id' => unit.id, 'professional_id' => nil)
      expect(body['appointments'].map { |item| item.values_at('id', 'editable', 'professional_id') })
        .to eq([[mirrored.id.to_s, false, nil], [native.id.to_s, true, professional.id.to_s]])
      expect(body['appointments'].last).to include('ends_at' => '2026-11-24T13:40:00Z', 'auris_conversation_id' => nil,
                                                   'created_via' => 'reception', 'clinic_unit_id' => unit.id)
    end

    it "adds the Agenda's own appointments to the agenda read from the clinic's ERP" do
      create(:account_integration, account: account, erp_source: erp)
      allow_any_instance_of(FakeAgendaSource).to receive(:appointments).and_return([appointment]) # rubocop:disable RSpec/AnyInstance

      get url, params: { from: '2026-11-24', to: '2026-11-24' }, headers: agent.create_new_auth_token, as: :json

      expect(response.parsed_body['appointments'].map { |item| item.values_at('id', 'editable') })
        .to eq([['10', false], [native.id.to_s, true]])
    end
  end

  it 'requires a user of the account' do
    get url, params: { from: '2026-11-24', to: '2026-11-24' }, as: :json

    expect(response).to have_http_status(:unauthorized)
  end
end
