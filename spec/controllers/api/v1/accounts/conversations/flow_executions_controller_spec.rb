require 'rails_helper'

RSpec.describe 'Conversation flow executions API', type: :request do
  let(:account) { create(:account, locale: 'en', ai_status_uses_attribute: true) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:inbox) { create(:inbox, account: account, channel: create(:channel_api, account: account)) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:base) { "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/flow_executions" }
  let!(:flow) do
    enable_flow_builder(account)
    published_flow(account: account, trigger: { type: 'manual' },
                   nodes: [{ id: 'q', type: 'question', data: { content: 'Nome?', target: { type: 'contact_name' } } }, { id: 'e', type: 'end' }],
                   edges: [%w[start out q], %w[q answered e], %w[q invalid e]])
  end

  before { create(:inbox_member, inbox: inbox, user: agent) }

  after { Current.reset }

  it 'starts a flow by hand, shows it and stops it leaving the AI off' do
    post base, params: { flow_id: flow.id }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:ok)
    run_flow_jobs

    get base, headers: agent.create_new_auth_token, as: :json
    body = response.parsed_body
    expect(body['current']).to include('flow_name' => flow.name, 'waiting_for' => 'reply')
    expect(body['events'].pluck('kind')).to include('started', 'message_sent')
    expect(body['available_flows'].pluck('id')).to include(flow.id)

    post "/api/v1/accounts/#{account.id}/flow_executions/#{body['current']['id']}/stop", headers: agent.create_new_auth_token, as: :json
    expect(response.parsed_body['ended_reason']).to eq('stopped_manually')
    expect(conversation.reload.ai_enabled).to be(false)
  end

  it 'ends a second run that needs the conversation another run holds' do
    Flows::StartService.new(flow: flow, conversation: conversation, started_by: :manual).perform
    run_flow_jobs
    post base, params: { flow_id: flow.id }, headers: agent.create_new_auth_token, as: :json
    run_flow_jobs

    expect(FlowExecution.find(response.parsed_body['id']).ended_reason).to eq('busy')
  end
end
