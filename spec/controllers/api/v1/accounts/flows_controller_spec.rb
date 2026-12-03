require 'rails_helper'

RSpec.describe 'Flows API', type: :request do
  let(:account) { create(:account, locale: 'en') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:headers) { admin.create_new_auth_token }
  let(:base) { "/api/v1/accounts/#{account.id}/flows" }

  before { enable_flow_builder(account) }

  after { Current.reset }

  def json = response.parsed_body

  it 'answers 403 without the flag and for agents' do
    get base, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized)

    account.disable_features!('flow_builder')
    get base, headers: headers, as: :json
    expect(response).to have_http_status(:forbidden)
  end

  it 'lists the flows and deletes softly only an archived one' do
    flow = create(:flow, account: account, name: 'Triagem')
    get base, headers: headers, as: :json

    expect(json['payload'].pluck('name')).to eq(['Triagem'])
    delete "#{base}/#{flow.id}", headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(flow.reload.deleted_at).to be_nil

    flow.update!(archived_at: Time.current)
    delete "#{base}/#{flow.id}", headers: headers, as: :json
    expect(flow.reload.deleted_at).to be_present
  end

  it 'archives like n8n: pauses, stops the runs in progress, never activates, and unarchives' do
    flow = published_flow(account: account, nodes: [{ id: 'e', type: 'end' }], edges: [%w[start out e]])
    conversation = create(:conversation, account: account)
    execution = FlowExecution.create!(account: account, flow: flow, flow_version: flow.published_version, conversation: conversation,
                                      contact: conversation.contact, started_by: 'manual', started_at: Time.current, status: :waiting,
                                      current_node_id: 'start', context: {})

    post "#{base}/#{flow.id}/archive", headers: headers, as: :json
    expect(json).to include('status' => 'paused', 'archived_at' => be_present)
    expect(execution.reload.status).to eq('stopped')

    patch "#{base}/#{flow.id}", params: { status: 'active' }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(Flows::StartService.new(flow: flow.reload, started_by: :manual, conversation: conversation).perform.reason).to eq(:archived)

    post "#{base}/#{flow.id}/unarchive", headers: headers, as: :json
    expect(json['archived_at']).to be_nil
    patch "#{base}/#{flow.id}", params: { status: 'active' }, headers: headers, as: :json
    expect(json['status']).to eq('active')
  end

  it 'creates from a template, saves the draft with lock_version and detects conflicts' do
    post base, params: { name: 'Triagem', template: 'triagem_primeira_consulta' }, headers: headers, as: :json
    flow = json
    expect(flow['draft_graph']['nodes'].pluck('type')).to include('menu', 'question', 'secretary')

    graph = flow['draft_graph'].merge('nodes' => flow['draft_graph']['nodes'].first(2), 'edges' => [])
    patch "#{base}/#{flow['id']}", params: { draft_graph: graph, lock_version: flow['lock_version'] }, headers: headers, as: :json
    expect(response).to have_http_status(:ok)

    patch "#{base}/#{flow['id']}", params: { draft_graph: graph, lock_version: flow['lock_version'] }, headers: headers, as: :json
    expect(response).to have_http_status(:conflict)
    expect(json['updated_by']['name']).to eq(admin.name)
  end

  it 'numbers the name of a flow created without one, like n8n' do
    create(:flow, account: account, name: 'Flow 2')
    create(:flow, account: account, name: 'Flow 2b')

    post base, headers: headers, as: :json
    expect(json['name']).to eq('Flow 3')
    # A blank flow opens empty: no gatilho until one is picked in the editor.
    expect(json['trigger']['type']).to be_nil
  end

  it 'runs a single-run flow now from its draft, and refuses a per-contact one' do
    flow = create(:flow, account: account, trigger: { type: 'manual', run_mode: 'once' },
                         draft_graph: flow_graph([{ id: 'n_end', type: 'end' }], [%w[start out n_end]]))
    post "#{base}/#{flow.id}/run_now", headers: headers, as: :json
    expect(response).to have_http_status(:success)
    expect(json).to include('test' => true, 'started_by' => 'manual')

    flow.update!(trigger: { type: 'manual', run_mode: 'per_contact' })
    post "#{base}/#{flow.id}/run_now", headers: headers, as: :json
    expect(json['reason']).to eq('not_single_run')
  end

  it 'keeps tidy tags and imports into a folder' do
    flow = create(:flow, account: account)
    patch "#{base}/#{flow.id}", params: { tags: [' Marketing ', 'marketing', 'Marketing', ''] }, headers: headers, as: :json
    expect(json['tags']).to eq(%w[Marketing marketing])

    patch "#{base}/#{flow.id}", params: { tags: [] }, headers: headers, as: :json
    expect(json['tags']).to eq([])

    folder = account.flow_folders.create!(name: 'Importados')
    exported = Flows::TransferService.new(account, user: admin).export(flow)
    post "#{base}/import", params: { flow: exported, folder_id: folder.id }, headers: headers, as: :json
    expect(json['flow']['folder_id']).to eq(folder.id)
  end

  it 'refuses to publish an invalid draft and activates after publishing' do
    post base, params: { name: 'Vazio' }, headers: headers, as: :json
    id = json['id']

    patch "#{base}/#{id}", params: { status: 'active' }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    post "#{base}/#{id}/publish", headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(json['errors'].pluck('code')).to include('missing_edge', 'invalid_trigger')

    flow = Flow.find(id)
    flow.update!(trigger: { type: 'manual' }, draft_graph: flow_graph([{ id: 'e', type: 'end' }], [%w[start out e]]))
    post "#{base}/#{id}/publish", headers: headers, as: :json
    expect(json['version']['number']).to eq(1)

    patch "#{base}/#{id}", params: { status: 'active' }, headers: headers, as: :json
    expect(json['status']).to eq('active')
  end

  it 'exports and imports keeping references by name and never leaking secret headers' do
    team = create(:team, account: account, name: 'Recepção')
    flow = create(:flow, account: account, name: 'Com webhook')
    header = { id: 'k', key: 'Authorization', value: 'segredo', secret: true }
    graph = flow_graph([{ id: 'h', type: 'webhook', data: { url: 'https://x.com', headers: [header] } },
                        { id: 't', type: 'transfer', data: { team_id: team.id } }], [%w[start out h], %w[h success t], %w[h failure t]])
    patch "#{base}/#{flow.id}", params: { draft_graph: graph }, headers: headers, as: :json
    expect(json['draft_graph']['nodes'].find { |n| n['id'] == 'h' }['data']['headers'].first['value']).to eq(Flow::SECRET_MASK)
    expect(flow.reload.secret_values).to eq('k' => 'segredo')

    get "#{base}/#{flow.id}/export", headers: headers, as: :json
    exported = json
    expect(exported.to_json).not_to include('segredo')

    other = create(:account)
    enable_flow_builder(other)
    other_admin = create(:user, account: other, role: :administrator)
    other_team = create(:team, account: other, name: 'Recepção')
    post "/api/v1/accounts/#{other.id}/flows/import", params: { flow: exported }, headers: other_admin.create_new_auth_token, as: :json

    transfer = json['flow']['draft_graph']['nodes'].find { |n| n['id'] == 't' }
    expect(transfer['data']['team_id']).to eq(other_team.id)
    expect(json['unresolved']).to be_empty
    expect(json['flow']['system_key']).to be_nil
  end

  it 'duplicates without the trigger inboxes and stops the conversations in progress' do
    flow = create(:flow, account: account, name: 'Triagem', trigger: { inbox_ids: [1, 2] })
    post "#{base}/#{flow.id}/duplicate", headers: headers, as: :json
    expect(json).to include('name' => 'Copy of Triagem', 'status' => 'draft')
    expect(json['trigger']['inbox_ids']).to eq([])

    post "#{base}/#{flow.id}/stop_executions", headers: headers, as: :json
    expect(json['stopped']).to eq(0)
  end

  it 'queues the AI assistant only with an OpenAI key and says so on the account' do
    flow = create(:flow, account: account)
    body = { request_id: 'r1', messages: [{ role: 'user', content: 'Explique' }], draft_graph: flow.draft_graph }
    post "#{base}/#{flow.id}/assistant", headers: headers, params: body, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    allow(Integrations::Openai::KeyValidator).to receive(:valid?).and_return(true)
    create(:integrations_hook, :openai, account: account, settings: { 'api_key' => 'k' })
    expect do
      post "#{base}/#{flow.id}/assistant", headers: headers, params: body, as: :json
    end.to have_enqueued_job(Flows::AssistantJob)
      .with(flow, admin, 'r1', include('messages' => [{ 'role' => 'user', 'content' => 'Explique' }], 'trigger' => nil))
    expect(response).to have_http_status(:accepted)

    get "/api/v1/accounts/#{account.id}", headers: headers, as: :json
    expect(json['flow_assistant_available']).to be(true)
  end
end
