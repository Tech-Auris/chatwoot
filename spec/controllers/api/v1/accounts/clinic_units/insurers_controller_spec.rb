require 'rails_helper'

RSpec.describe 'Clinic unit insurers and payment API', type: :request do
  let(:account) { create(:account, internal_onboarding_migrated: true) }
  let(:unit) { create(:clinic_unit, account: account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:base_url) { "/api/v1/accounts/#{account.id}/clinic_units/#{unit.id}" }

  it 'creates an insurer with its plans and an excluded plan with the reason' do
    post "#{base_url}/insurers", headers: admin.create_new_auth_token, as: :json, params: {
      name: 'Unimed', ans_code: '123456', integration_code: '42', plans_scope: 'all',
      plans: [{ name: 'Nacional' }, { name: 'Básico', excluded: true, exclusion_reason: 'Rede restrita' }]
    }

    payload = response.parsed_body['payload']
    expect(payload).to include('name' => 'Unimed', 'integration_code' => '42', 'plans_scope' => 'all')
    expect(payload['plans'].find { |plan| plan['name'] == 'Básico' }).to include('excluded' => true, 'exclusion_reason' => 'Rede restrita')
  end

  it 'leaves a deactivated insurer out of ?active=true' do
    active = create(:clinic_insurer, clinic_unit: unit)
    inactive = create(:clinic_insurer, clinic_unit: unit)
    patch "#{base_url}/insurers/#{inactive.id}", headers: admin.create_new_auth_token, as: :json, params: { active: false }

    get "#{base_url}/insurers", params: { active: 'true' }, headers: agent.create_new_auth_token

    expect(response.parsed_body['payload'].pluck('id')).to eq([active.id])
  end

  it 'saves payment methods and price tables of the unit' do
    post "#{base_url}/private_payment_methods", headers: admin.create_new_auth_token, as: :json,
                                                params: { payment_method: 'card_installments', notes: 'até 6x sem juros' }
    post "#{base_url}/price_tables", headers: admin.create_new_auth_token, as: :json, params: { name: 'Social' }

    get "#{base_url}/private_payment_methods", headers: agent.create_new_auth_token
    expect(response.parsed_body['payload'].first).to include('payment_method' => 'card_installments', 'notes' => 'até 6x sem juros')
    get "#{base_url}/price_tables", headers: agent.create_new_auth_token
    expect(response.parsed_body['payload'].pluck('name')).to eq(['Social'])
  end

  it 'lets an agent read but not edit, and keeps other accounts out' do
    post "#{base_url}/insurers", headers: agent.create_new_auth_token, as: :json, params: { name: 'Unimed' }
    expect(response).to have_http_status(:unauthorized)

    other_unit = create(:clinic_unit)
    get "/api/v1/accounts/#{account.id}/clinic_units/#{other_unit.id}/insurers", headers: admin.create_new_auth_token
    expect(response).to have_http_status(:not_found)
  end
end
