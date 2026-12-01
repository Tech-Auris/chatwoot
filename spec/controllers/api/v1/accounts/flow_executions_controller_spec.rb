require 'rails_helper'

RSpec.describe 'Flow executions API', type: :request do
  let(:account) { create(:account, locale: 'en') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:headers) { admin.create_new_auth_token }
  let(:contact) { create(:contact, account: account, name: 'Maria') }
  let!(:flow) do
    enable_flow_builder(account)
    published_flow(account: account, trigger: { type: 'manual' }, nodes: [{ id: 'e', type: 'end' }], edges: [%w[start out e]])
  end
  let(:base) { "/api/v1/accounts/#{account.id}/flows/#{flow.id}/executions" }

  after { Current.reset }

  def json = response.parsed_body

  def execution(status, started_at, **attributes)
    create_execution = FlowExecution.create!(account: account, flow: flow, flow_version: flow.published_version, contact: contact,
                                             started_by: 'trigger', started_at: started_at, status: status, context: {}, **attributes)
    create_execution.log!('started', flow_name: flow.name)
    create_execution
  end

  it 'lists the runs newest first, filtered by status and start date' do
    old = execution(:failed, 3.days.ago, ended_reason: 'error')
    recent = execution(:completed, 1.hour.ago)
    waiting = execution(:waiting, 5.minutes.ago)

    get base, headers: headers, as: :json
    expect(json['payload'].pluck('id')).to eq([waiting.id, recent.id, old.id])
    expect(json['payload'].first).to include('contact' => { 'id' => contact.id, 'name' => 'Maria' }, 'conversation_display_id' => nil)
    expect(json['meta']).to eq('page' => 1, 'has_more' => false)

    get base, params: { status: 'failed' }, headers: headers
    expect(json['payload'].pluck('id')).to eq([old.id])

    get base, params: { started_from: 2.days.ago.to_i, started_to: 30.minutes.ago.to_i }, headers: headers
    expect(json['payload'].pluck('id')).to eq([recent.id])
  end

  it 'pages by 50' do
    51.times { |index| execution(:completed, index.minutes.ago) }

    get base, params: { page: 2 }, headers: headers
    expect(json['payload'].size).to eq(1)
    expect(json['meta']).to eq('page' => 2, 'has_more' => false)
  end

  it 'shows one run with its events and the graph it used, and stops a run without a conversation' do
    run = execution(:waiting, 1.minute.ago)

    get "#{base}/#{run.id}", headers: headers, as: :json
    expect(json['events'].pluck('kind')).to eq(['started'])
    expect(json['graph']['nodes'].pluck('id')).to include('start', 'e')

    post "/api/v1/accounts/#{account.id}/flow_executions/#{run.id}/stop", headers: headers, as: :json
    expect(json).to include('status' => 'stopped', 'ended_reason' => 'stopped_manually')
  end

  it 'is for administrators and managers' do
    get base, headers: create(:user, account: account, role: :agent).create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized)
  end
end
