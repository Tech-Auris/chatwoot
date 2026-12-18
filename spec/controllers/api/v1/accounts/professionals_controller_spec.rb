require 'rails_helper'

RSpec.describe 'Professionals API', type: :request do
  let(:account) { create(:account, internal_onboarding_migrated: true) }
  let(:unit) { create(:clinic_unit, account: account) }
  let(:insurer) { create(:clinic_insurer, clinic_unit: unit) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:base_url) { "/api/v1/accounts/#{account.id}/professionals" }

  it 'creates a professional with specialties, schedule and insurer rules per unit' do
    post base_url, headers: admin.create_new_auth_token, as: :json, params: {
      prefix: 'dra', name: 'Ana Souza', council: 'CRM', council_number: '12345', council_uf: 'SP', age_scope: 'all',
      specialties: ['Dermatologia'],
      units: [{
        clinic_unit_id: unit.id, insurers_scope: 'all',
        schedules: [{ weekday: 1, starts_at: '08:00', ends_at: '12:00' }, { weekday: 1, starts_at: '14:00', ends_at: '18:00' }],
        insurers: [{ clinic_insurer_id: insurer.id, excluded: true, exclusion_reason: 'Não credenciada' }]
      }]
    }

    payload = response.parsed_body['payload']
    expect(payload).to include('name' => 'Ana Souza', 'specialties' => ['Dermatologia'], 'council_number' => '12345')
    expect(payload['units'].first['schedules'].pluck('starts_at')).to eq(%w[08:00 14:00])
    expect(payload['units'].first['insurers'].first).to include('excluded' => true, 'exclusion_reason' => 'Não credenciada')
  end

  it "lists a unit's professionals with the specialties catalog" do
    professional = create(:professional, account: account, specialty_names: ['Pediatria'])
    create(:professional_unit, professional: professional, clinic_unit: unit)
    create(:professional, account: account)

    get base_url, params: { clinic_unit_id: unit.id }, headers: agent.create_new_auth_token

    expect(response.parsed_body['payload'].pluck('id')).to eq([professional.id])
    expect(response.parsed_body['specialties']).to eq(['Pediatria'])
  end

  it 'saves price lines for the unit and refuses an agent edit' do
    professional = create(:professional, account: account)
    create(:professional_unit, professional: professional, clinic_unit: unit)
    procedure = create(:clinic_procedure, clinic_unit: unit)
    prices_url = "#{base_url}/#{professional.id}/prices?clinic_unit_id=#{unit.id}"

    post prices_url, headers: admin.create_new_auth_token, as: :json,
                     params: { clinic_procedure_id: procedure.id, clinic_insurer_id: insurer.id, price_state: 'copay', amount_cents: 5000 }
    get prices_url, headers: agent.create_new_auth_token
    expect(response.parsed_body['payload'].first).to include('price_state' => 'copay', 'amount_cents' => 5000)

    post prices_url, headers: agent.create_new_auth_token, as: :json, params: { clinic_procedure_id: procedure.id, price_state: 'free' }
    expect(response).to have_http_status(:unauthorized)
  end
end
