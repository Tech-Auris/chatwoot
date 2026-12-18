require 'rails_helper'

# The AI setup belongs to the full console: a super admin with a restricted
# role (financial, commercial, legal) neither reads nor edits it.
RSpec.describe 'Super admin AI setup API with a restricted role', type: :request do
  let(:account) { create(:account) }

  SuperAdmin::ROLES.each do |role|
    it "refuses reads and edits to the #{role} role" do
      user = create(:super_admin, super_admin_role: role)
      headers = { api_access_token: user.access_token.token }

      get '/api/v1/super_admin/accounts', headers: headers, as: :json
      expect(response).to have_http_status(:forbidden)

      patch "/api/v1/super_admin/accounts/#{account.id}/follow_up", params: { steps: [30] }, headers: headers, as: :json
      expect(response).to have_http_status(:forbidden)
    end
  end

  it 'keeps answering the full super admin' do
    get '/api/v1/super_admin/accounts', headers: { api_access_token: create(:super_admin).access_token.token }, as: :json

    expect(response).to have_http_status(:success)
  end

  it 'tells the MCP which role the super admin has' do
    user = create(:super_admin, super_admin_role: SuperAdmin::LEGAL_ROLE)

    get '/api/v1/profile', headers: { api_access_token: user.access_token.token }, as: :json

    expect(response.parsed_body['super_admin_role']).to eq('legal')
  end

  it 'leaves the role out of a clinic user profile' do
    user = create(:user, account: account)

    get '/api/v1/profile', headers: { api_access_token: user.access_token.token }, as: :json

    expect(response.parsed_body).not_to have_key('super_admin_role')
  end
end
