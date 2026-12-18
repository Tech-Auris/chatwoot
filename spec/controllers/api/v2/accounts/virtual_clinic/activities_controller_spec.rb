require 'rails_helper'

RSpec.describe 'Auris Agents activity API', type: :request do
  let(:account) { create(:account, virtual_clinic_enabled: true) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:other) { create(:user, account: account, role: :administrator) }
  let(:thread) { VirtualClinicThread.create!(account: account, user: admin, persona: :manager) }
  let(:url) { "/api/v2/accounts/#{account.id}/virtual_clinic/activity" }

  before do
    allow(ActionCable.server).to receive(:broadcast)
    answer = thread.messages.create!(role: :assistant, status: :pending)
    VirtualClinic::Activity.new(answer).step!(:tool, 'AURIS_AGENTS.ACTIVITY.CHECKING_SCHEDULE', agent_key: 'manager')
  end

  it 'gives back the run going on, for the page opened mid-work' do
    get url, params: { conversation_type: 'ai_thread', conversation_id: thread.id }, headers: admin.create_new_auth_token

    expect(response).to have_http_status(:ok)
    run = response.parsed_body['runs'].first
    expect(run['steps'].map { |step| step['label_key'] }).to eq(['AURIS_AGENTS.ACTIVITY.CHECKING_SCHEDULE'])
    expect(run).not_to have_key('user_id')
  end

  it "does not show someone else's conversation" do
    get url, params: { conversation_type: 'ai_thread', conversation_id: thread.id }, headers: other.create_new_auth_token

    expect(response).to have_http_status(:not_found)
  end
end
