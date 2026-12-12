require 'rails_helper'

RSpec.describe 'Flow folders API', type: :request do
  let(:account) { create(:account, locale: 'en') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:headers) { admin.create_new_auth_token }
  let(:base) { "/api/v1/accounts/#{account.id}/flow_folders" }

  before { enable_flow_builder(account) }

  after { Current.reset }

  def json = response.parsed_body

  it 'is for administrators and managers only' do
    get base, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it 'creates nested folders, renames them and files a new flow in one' do
    post base, params: { name: 'Marketing' }, headers: headers, as: :json
    parent_id = json['id']
    post base, params: { name: 'Campanhas', parent_id: parent_id }, headers: headers, as: :json
    expect(json).to include('name' => 'Campanhas', 'parent_id' => parent_id)

    patch "#{base}/#{json['id']}", params: { name: 'Campanhas 2027' }, headers: headers, as: :json
    expect(json['name']).to eq('Campanhas 2027')

    post "/api/v1/accounts/#{account.id}/flows", params: { folder_id: parent_id }, headers: headers, as: :json
    expect(json['folder_id']).to eq(parent_id)

    get base, headers: headers, as: :json
    expect(json['payload'].pluck('name')).to eq(['Campanhas 2027', 'Marketing'])
  end

  it 'moves a flow between folders and refuses a folder of another account' do
    folder = account.flow_folders.create!(name: 'Marketing')
    other = create(:account).flow_folders.create!(name: 'Alheia')
    flow = create(:flow, account: account)

    patch "/api/v1/accounts/#{account.id}/flows/#{flow.id}", params: { folder_id: folder.id }, headers: headers, as: :json
    expect(flow.reload.folder_id).to eq(folder.id)

    patch "/api/v1/accounts/#{account.id}/flows/#{flow.id}", params: { folder_id: other.id }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(flow.reload.folder_id).to eq(folder.id)
  end

  it 'hands the flows and subfolders of a deleted folder to its parent' do
    root = account.flow_folders.create!(name: 'Marketing')
    folder = account.flow_folders.create!(name: 'Campanhas', parent: root)
    child = account.flow_folders.create!(name: 'Black Friday', parent: folder)
    flow = create(:flow, account: account, folder: folder)

    delete "#{base}/#{folder.id}", headers: headers, as: :json

    expect(response).to have_http_status(:ok)
    expect(FlowFolder.exists?(folder.id)).to be(false)
    expect(flow.reload.folder_id).to eq(root.id)
    expect(child.reload.parent_id).to eq(root.id)
  end
end
