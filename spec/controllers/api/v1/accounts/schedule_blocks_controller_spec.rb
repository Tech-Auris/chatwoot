require 'rails_helper'

RSpec.describe 'Schedule blocks API', type: :request do
  let(:account) { create(:account, erp_enabled: true) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:headers) { agent.create_new_auth_token }
  let(:url) { "/api/v1/accounts/#{account.id}/schedule_blocks" }
  let(:unit) { create(:clinic_unit, account: account) }
  let(:professional) { create(:professional, account: account) }

  it "blocks a professional's period, lists it and unblocks it" do
    post url, params: { clinic_unit_id: unit.id, professional_id: professional.id, starts_at: '2026-12-21T08:00:00-03:00',
                        ends_at: '2026-12-21T12:00:00-03:00', reason: 'Congresso' }, headers: headers, as: :json

    expect(response).to have_http_status(:ok)
    block = account.schedule_blocks.sole
    expect(block).to have_attributes(professional: professional, reason: 'Congresso', created_by: agent)

    get url, params: { from: '2026-12-21T00:00:00-03:00', to: '2026-12-22T00:00:00-03:00' }, headers: headers, as: :json
    expect(response.parsed_body['payload'].sole).to include('reason' => 'Congresso', 'starts_at' => '2026-12-21T08:00:00-03:00')

    delete "#{url}/#{block.id}", headers: headers, as: :json
    expect(account.schedule_blocks.count).to eq(0)
  end

  it 'blocks the whole unit without a professional' do
    post url, params: { clinic_unit_id: unit.id, starts_at: '2026-12-25T00:00:00-03:00', ends_at: '2026-12-26T00:00:00-03:00' },
              headers: headers, as: :json

    expect(account.schedule_blocks.sole.professional).to be_nil
  end

  it 'answers 403 on the Free plan' do
    account.update!(erp_enabled: false)

    post url, params: { clinic_unit_id: unit.id, starts_at: '2026-12-25T00:00:00-03:00', ends_at: '2026-12-26T00:00:00-03:00' },
              headers: headers, as: :json

    expect(response).to have_http_status(:forbidden)
    expect(account.schedule_blocks.count).to eq(0)
  end
end
