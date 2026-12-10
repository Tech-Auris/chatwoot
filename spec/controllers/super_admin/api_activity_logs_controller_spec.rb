require 'rails_helper'

RSpec.describe 'Super Admin changes made through the API', type: :request do
  let(:super_admin) { create(:super_admin, name: 'Agente Engenharia') }
  let!(:account) { create(:account, name: 'Clínica Leger') }

  before { sign_in(super_admin, scope: :super_admin) }

  it 'lists what super admins changed through the API, and nothing else' do
    Current.audit_source = 'api'
    Current.audit_actor = super_admin
    account.update!(follow_up: { steps: [45] })
    Current.audit_source = 'super_admin'
    account.update!(name: 'Clínica Leger Centro')
    Current.reset

    get '/super_admin/api_activity_logs'

    expect(response).to have_http_status(:success)
    expect(response.body).to include('Agente Engenharia', 'Clínica Leger Centro', 'settings')
    expect(response.body).not_to include('<strong>name</strong>')
  end
end
