require 'rails_helper'

RSpec.describe 'Virtual clinic runs API', type: :request do
  let(:account) { create(:account, virtual_clinic_enabled: true, mcp_enabled: true) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:other) { create(:user, account: account, role: :administrator) }
  let(:url) { "/api/v2/accounts/#{account.id}/virtual_clinic/runs" }

  def run_of(user, **attributes)
    VirtualClinicRoutineRun.create!(account: account, user: user, agent_key: 'manager', kind: :routine, prompt: 'Resumo',
                                    started_at: Time.current, **attributes)
  end

  before do
    allow(Integrations::Openai::KeyValidator).to receive(:valid?).and_return(true)
    create(:integrations_hook, :openai, account: account)
  end

  it 'lists only the runs of the person' do
    mine = run_of(admin)
    run_of(other)

    get url, headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body['runs'].pluck('id')).to eq([mine.id])
  end

  it 'stops a run that has not started writing and audits it' do
    run = run_of(admin)

    post "#{url}/#{run.id}/stop", headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body['status']).to eq('cancelled')
    expect(account.virtual_clinic_audit_logs.last).to have_attributes(action: 'run_stopped', subject_id: run.id)
  end

  it 'asks the answer being written to stop' do
    run = run_of(admin, message_id: 4242)

    post "#{url}/#{run.id}/stop", headers: admin.create_new_auth_token, as: :json

    expect(VirtualClinic::Stop.requested?(4242)).to be(true)
  ensure
    Redis::Alfred.delete(VirtualClinic::Stop.key(4242))
  end

  it 'does not stop a run of someone else' do
    run = run_of(other)

    post "#{url}/#{run.id}/stop", headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:not_found)
    expect(run.reload).to be_running
  end

  it 'discards the requests of a run that was stopped' do
    run = run_of(admin)
    pending = account.virtual_clinic_pending_actions.create!(user: admin, run: run, agent_key: 'manager', action_key: 'adicionar_etiqueta',
                                                             params: {}, original_params: {})

    post "#{url}/#{run.id}/stop", headers: admin.create_new_auth_token, as: :json

    expect(pending.reload).to be_discarded
  end
end
