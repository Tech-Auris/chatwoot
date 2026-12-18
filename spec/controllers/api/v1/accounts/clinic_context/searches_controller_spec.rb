require 'rails_helper'

RSpec.describe 'Clinic context search API', type: :request do
  let(:account) { create(:account, internal_onboarding_migrated: true) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/clinic_context/search" }

  before do
    allow(Clinic::Embedding).to receive(:query_vector).and_return(nil)
    unit = create(:clinic_unit, account: account, name: 'Centro')
    create(:clinic_procedure, clinic_unit: unit, name: 'Limpeza de pele', price_state: 'amount', base_price_cents: 15_000)
    Clinic::SearchIndexer.new(account).perform
  end

  it 'answers the search to the account API access token' do
    post url, params: { query: 'quanto custa limpeza de pele', entity_types: ['ppcp_preco'], unidade: 'Centro', match_count: 3 },
              headers: { api_access_token: agent.access_token.token }, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.first).to include(
      'entity_type' => 'ppcp_preco', 'titulo' => 'Preço: Limpeza de pele',
      'texto' => "Preço de Limpeza de pele, na unidade Centro\nParticular: R$ 150,00", 'refs' => include('procedure_id')
    )
    expect(response.parsed_body.first['score']).to be_positive
  end

  it 'answers 404 to an account still on the Dashboard' do
    account.update!(internal_onboarding_migrated: false)

    post url, params: { query: 'limpeza' }, headers: { api_access_token: agent.access_token.token }, as: :json

    expect(response).to have_http_status(:not_found)
    expect(response.parsed_body['error']).to eq('The clinic search is only available for accounts migrated off the Dashboard')
  end

  it 'is closed to anonymous callers and to users outside the account' do
    post url, params: { query: 'limpeza' }, as: :json
    expect(response).to have_http_status(:unauthorized)

    outsider = create(:user, account: create(:account), role: :agent)
    post url, params: { query: 'limpeza' }, headers: { api_access_token: outsider.access_token.token }, as: :json
    expect(response).to have_http_status(:unauthorized)
  end
end
