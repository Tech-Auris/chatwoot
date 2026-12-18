require 'rails_helper'

RSpec.describe 'Auris Agents routines API', type: :request do
  let(:account) { create(:account, virtual_clinic_enabled: true, mcp_enabled: true) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:url) { "/api/v2/accounts/#{account.id}/virtual_clinic/routines" }
  let(:params) do
    { agent_key: 'manager', prompt: 'Resumo das faltas de ontem', trigger_type: 'schedule',
      schedule: { kind: 'weekly', time: '08:00', weekdays: [1, 3] } }
  end

  it 'refuses routines on the Free plan' do
    allow(VirtualClinic::Plan).to receive(:standard?).and_return(false)
    post url, params: params, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:forbidden)
    expect(response.parsed_body['error']).to eq('plan_required')
  end

  context 'when on the Padrão plan' do
    before { allow(VirtualClinic::Plan).to receive(:standard?).and_return(true) }

    it 'creates the confirmed routine, lists it with its cost, pauses, resumes and deletes it' do
      post url, params: params, headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
      id = response.parsed_body['id']
      expect(response.parsed_body).to include('status' => 'active', 'cost_usd' => 0.0)

      patch "#{url}/#{id}", params: { status: 'paused' }, headers: admin.create_new_auth_token, as: :json
      expect(response.parsed_body['status']).to eq('paused')
      patch "#{url}/#{id}", params: { status: 'active' }, headers: admin.create_new_auth_token, as: :json
      expect(response.parsed_body['status']).to eq('active')

      get url, headers: admin.create_new_auth_token, as: :json
      expect(response.parsed_body['routines'].pluck('id')).to eq([id])

      delete "#{url}/#{id}", headers: admin.create_new_auth_token, as: :json
      expect(account.virtual_clinic_routines).to be_empty
      expect(account.virtual_clinic_audit_logs.pluck(:action))
        .to eq(%w[routine_created routine_paused routine_resumed routine_deleted])
    end

    it 'stops at the limit of active routines' do
      with_modified_env AURIS_AGENTS_MAX_ROUTINES: '1' do
        2.times { post url, params: params, headers: admin.create_new_auth_token, as: :json }
      end

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'refuses an agent the person cannot talk to' do
      agent = create(:user, account: account, role: :agent)

      post url, params: params, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end
end
