require 'rails_helper'

RSpec.describe 'Clinic units API', type: :request do
  let(:account) { create(:account, internal_onboarding_migrated: true) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:base_url) { "/api/v1/accounts/#{account.id}/clinic_units" }

  it 'creates a unit with its differentials and business hours' do
    post base_url, headers: admin.create_new_auth_token, as: :json, params: {
      name: 'Centro', late_tolerance_minutes: 15, cancellation_policy_state: 'rules', cancellation_rules: ['Avisar com 24h'],
      phones: [{ sector: 'Recepção', number: '1133334444' }], infrastructure: { wifi: true },
      differentials: [{ category: 'specialization', text: 'Único serviço de X na cidade' }],
      business_hours: [{ weekday: 1, active: true, opens_at: '08:00', closes_at: '18:00' }]
    }

    expect(response).to have_http_status(:success)
    payload = response.parsed_body['payload']
    expect(payload).to include('name' => 'Centro', 'late_tolerance_minutes' => 15, 'infrastructure' => { 'wifi' => true })
    expect(payload['differentials'].pluck('text')).to eq(['Único serviço de X na cidade'])
    expect(payload['business_hours'].first).to include('weekday' => 1, 'opens_at' => '08:00', 'closes_at' => '18:00')
    expect(payload['completeness']['missing'].pluck('field')).not_to include('business_hours', 'late_tolerance_minutes')
  end

  it 'lets an agent read but not edit' do
    unit = create(:clinic_unit, account: account)

    get base_url, headers: agent.create_new_auth_token, as: :json
    expect(response.parsed_body['payload'].pluck('id')).to eq([unit.id])

    patch "#{base_url}/#{unit.id}", headers: agent.create_new_auth_token, as: :json, params: { name: 'Outro' }
    expect(response).to have_http_status(:unauthorized)
  end

  it 'is closed to an account still on the Dashboard' do
    account.update!(internal_onboarding_migrated: false)

    get base_url, headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it 'rejects invalid data without saving part of it' do
    unit = create(:clinic_unit, account: account)

    patch "#{base_url}/#{unit.id}", headers: admin.create_new_auth_token, as: :json,
                                    params: { name: 'Novo nome', differentials: [{ category: 'nope', text: 'x' }] }

    expect(response).to have_http_status(:unprocessable_entity)
    expect(unit.reload.name).not_to eq('Novo nome')
  end
end
