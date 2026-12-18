require 'rails_helper'

RSpec.describe 'Agenda slots API', type: :request do
  let(:account) { create(:account, erp_enabled: true) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/agenda/slots" }
  let(:unit) { create(:clinic_unit, account: account) }
  let(:procedure) { create(:clinic_procedure, clinic_unit: unit, duration_minutes: 60) }
  let(:link) { create(:professional_unit, professional: create(:professional, account: account), clinic_unit: unit) }

  before do
    travel_to Time.zone.parse('2026-12-18 12:00:00 UTC')
    link.schedules.create!(weekday: 1, starts_at: '09:00', ends_at: '11:00')
  end

  it 'lists the free slots with the duration of the procedure' do
    get url, params: { from: '2026-12-21', to: '2026-12-21', clinic_procedure_id: procedure.id }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['payload'].pluck('starts_at', 'ends_at')).to eq(
      [%w[2026-12-21T09:00:00-03:00 2026-12-21T10:00:00-03:00], %w[2026-12-21T10:00:00-03:00 2026-12-21T11:00:00-03:00]]
    )
  end

  it 'refuses a period too long' do
    get url, params: { from: '2026-12-01', to: '2026-12-31' }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'answers 403 on the Free plan' do
    account.update!(erp_enabled: false)

    get url, params: { from: '2026-12-21', to: '2026-12-21' }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:forbidden)
  end
end
