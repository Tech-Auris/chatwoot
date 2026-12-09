require 'rails_helper'

RSpec.describe 'Retrospective API', type: :request do
  let(:account) { create(:account, name: 'Clínica Sorriso Pleno') }
  let(:manager) { create(:user, account: account, role: :manager) }
  let(:url) { "/api/v1/accounts/#{account.id}/retrospective?year=2026" }
  let(:tz) { ActiveSupport::TimeZone['America/Sao_Paulo'] }

  before do
    account.enable_features!('retrospective_2026')
    account.update!(internal_attributes: { 'retrospective_2026' => {
                      'from' => tz.local(2026, 1, 1).iso8601, 'to' => tz.local(2026, 12, 14).end_of_day.iso8601,
                      'slides' => [{ 'key' => 'ai_conversations', 'value' => 4812 }]
                    } })
  end

  it 'gives managers the stored numbers during the campaign' do
    travel_to(tz.local(2026, 12, 15, 9)) { get url, headers: manager.create_new_auth_token, as: :json }

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('account_name' => 'Clínica Sorriso Pleno', 'to' => tz.local(2026, 12, 14).end_of_day.iso8601,
                                            'starts_at' => tz.local(2026, 12, 15).iso8601,
                                            'slides' => [{ 'key' => 'ai_conversations', 'value' => 4812 }])
  end

  it 'has nothing to show before 15/12 unless the preview is on' do
    travel_to(tz.local(2026, 12, 10, 9)) do
      get url, headers: manager.create_new_auth_token, as: :json
      expect(response).to have_http_status(:no_content)

      account.enable_features!('retrospective_2026_preview')
      get url, headers: manager.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
    end
  end

  it 'is open to administrators and refused to agents' do
    admin = create(:user, account: account, role: :administrator)
    agent = create(:user, account: account, role: :agent)

    travel_to(tz.local(2026, 12, 15, 9)) do
      get url, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)

      get url, headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unauthorized)
    end
  end
end
