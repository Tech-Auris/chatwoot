require 'rails_helper'

RSpec.describe 'Auris Agents own job title API', type: :request do
  let(:account) { create(:account, virtual_clinic_enabled: true) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v2/accounts/#{account.id}/virtual_clinic/profile" }

  it 'saves the job title of the person in this clinic' do
    patch url, params: { title: ' Recepção ' }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(agent.account_users.find_by(account: account).title).to eq('Recepção')
  end

  it 'refuses a title over 40 characters' do
    patch url, params: { title: 'a' * 41 }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
  end
end
