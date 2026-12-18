require 'rails_helper'

RSpec.describe 'Clinic unit procedures API', type: :request do
  let(:account) { create(:account, internal_onboarding_migrated: true) }
  let(:unit) { create(:clinic_unit, account: account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:base_url) { "/api/v1/accounts/#{account.id}/clinic_units/#{unit.id}" }
  let!(:kind) { create(:procedure_category_kind, name: 'Consultas') }

  it 'creates a category and a procedure in it, and filters by category' do
    post "#{base_url}/procedure_categories", headers: admin.create_new_auth_token, as: :json,
                                             params: { procedure_category_kind_id: kind.id }
    category_id = response.parsed_body['payload']['id']
    expect(response.parsed_body['payload']['display_name']).to eq('Consultas')

    post "#{base_url}/procedures", headers: admin.create_new_auth_token, as: :json, params: {
      name: 'Consulta cardiológica', clinic_procedure_category_id: category_id, duration_minutes: 30,
      price_state: 'amount', base_price_cents: 35_000, patient_guidance: 'Trazer exames anteriores'
    }
    create(:clinic_procedure, clinic_unit: unit)

    get "#{base_url}/procedures", params: { category_id: category_id }, headers: agent.create_new_auth_token

    expect(response.parsed_body['payload']).to contain_exactly(
      include('name' => 'Consulta cardiológica', 'base_price_cents' => 35_000, 'ai_bookable' => true,
              'patient_guidance' => 'Trazer exames anteriores')
    )
  end

  it 'lists the global category types with the categories' do
    get "#{base_url}/procedure_categories", headers: agent.create_new_auth_token

    expect(response.parsed_body['kinds'].pluck('name')).to include('Consultas')
  end

  it 'refuses a wrong TUSS and an agent edit' do
    post "#{base_url}/procedures", headers: admin.create_new_auth_token, as: :json, params: { name: 'Raio-X', tuss_code: '123' }
    expect(response).to have_http_status(:unprocessable_entity)

    post "#{base_url}/procedures", headers: agent.create_new_auth_token, as: :json, params: { name: 'Raio-X' }
    expect(response).to have_http_status(:unauthorized)
  end
end
