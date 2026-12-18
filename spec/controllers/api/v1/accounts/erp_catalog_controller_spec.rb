require 'rails_helper'

RSpec.describe 'ERP catalog API', type: :request do
  let(:erp) { create(:erp_source, name: 'Sistema X') }
  let(:account) { create(:account, erp_source: erp, internal_onboarding_migrated: true) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/erp_catalog" }
  let(:fake_source) do
    Class.new(ErpCatalog::Source) do
      define_method(:categories) { %w[procedures] }
      define_method(:fetch) { |_category, _scope| Array.new(60) { |index| { code: index.to_s, name: "Consulta #{index}" } } }
    end
  end

  before do
    stub_const('FakeCatalogSource', fake_source)
    stub_const('ErpCatalog::Source::SOURCES', { erp.id => 'FakeCatalogSource' })
    create(:account_integration, account: account, erp_source: erp)
  end

  it 'searches the items of a category, up to 50' do
    get "#{url}/procedures", params: { q: 'consulta' }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['payload'].size).to eq(50)
    expect(response.parsed_body['payload'].first).to eq('code' => '0', 'name' => 'Consulta 0')
  end

  it 'does not let an agent search' do
    get "#{url}/procedures", headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unauthorized)
  end

  it 'resolves codes to names for every member, nil when the ERP does not have it' do
    get "#{url}/procedures/resolve", params: { codes: %w[3 999] }, headers: agent.create_new_auth_token

    expect(response.parsed_body['payload']).to eq('3' => 'Consulta 3', '999' => nil)
  end

  it 'answers 404 for a category the ERP cannot list' do
    get "#{url}/professionals", headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:not_found)
  end

  it 'answers 502 when the ERP fails' do
    allow_any_instance_of(FakeCatalogSource).to receive(:fetch).and_raise(ErpCatalog::Source::Error, 'o sistema não respondeu') # rubocop:disable RSpec/AnyInstance

    get "#{url}/procedures", headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:bad_gateway)
    expect(response.parsed_body['message']).to eq('o sistema não respondeu')
  end

  it 'tells the account screens the ERP name and its categories' do
    get "/api/v1/accounts/#{account.id}", headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body.slice('erp_catalog_name', 'erp_catalog_categories'))
      .to eq('erp_catalog_name' => 'Sistema X', 'erp_catalog_categories' => ['procedures'])
  end

  it 'answers 404 and no categories without an ERP connected' do
    account.account_integrations.destroy_all

    get "#{url}/procedures", headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:not_found)

    get "/api/v1/accounts/#{account.id}", headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body.slice('erp_catalog_name', 'erp_catalog_categories'))
      .to eq('erp_catalog_name' => nil, 'erp_catalog_categories' => [])
  end
end
