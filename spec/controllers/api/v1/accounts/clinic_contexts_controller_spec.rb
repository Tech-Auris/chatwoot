require 'rails_helper'

RSpec.describe 'Clinic context API', type: :request do
  let(:account) { create(:account, internal_onboarding_migrated: true) }
  let(:ai_user) { create(:user, account: account, role: :agent) }
  let(:headers) { { api_access_token: ai_user.access_token.token } }
  let(:url) { "/api/v1/accounts/#{account.id}/clinic_context" }

  before { create(:clinic_unit, account: account, name: 'Centro') }

  it 'returns the clinic context to the access token of a member' do
    get url, headers: headers, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['unidade'].pluck('nome')).to eq(['Centro'])
    expect(response.headers['ETag']).to be_present
  end

  it 'answers 304 while the context is the same and 200 once it changes' do
    get url, headers: headers, as: :json
    etag = response.headers['ETag']

    get url, headers: headers.merge('If-None-Match' => etag), as: :json
    expect(response).to have_http_status(:not_modified)

    create(:clinic_unit, account: account, name: 'Norte')
    get url, headers: headers.merge('If-None-Match' => etag), as: :json
    expect(response).to have_http_status(:ok)
    expect(response.headers['ETag']).not_to eq(etag)
  end

  it 'answers 404 for an account still on the Dashboard' do
    account.update!(internal_onboarding_migrated: false)

    get url, headers: headers, as: :json

    expect(response).to have_http_status(:not_found)
  end

  it 'is closed to someone outside the account' do
    get url, headers: { api_access_token: create(:user).access_token.token }, as: :json

    expect(response).to have_http_status(:unauthorized)
  end
end
