require 'rails_helper'

RSpec.describe 'Clinic AI profile API', type: :request do
  let(:account) { create(:account, internal_onboarding_migrated: true) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/clinic_ai_profile" }

  it 'shows the assistant and its tools to every member' do
    create(:account_ai_profile, account: account, restrictions: ['NUNCA dar diagnóstico'])
    create(:account_ai_tool, account: account, ai_tool: create(:ai_tool, name: 'Agenda'), enabled: false)

    get url, headers: agent.create_new_auth_token, as: :json

    expect(response.parsed_body['payload']).to include(
      'assistant_name' => 'Clara', 'restrictions' => ['NUNCA dar diagnóstico'], 'tools' => [{ 'name' => 'Agenda', 'enabled' => false }]
    )
  end

  it 'lets an administrator rename the secretary, which renames the Clínica virtual secretary too' do
    admin = create(:user, account: account, role: :administrator)
    create(:account_ai_profile, account: account, objective: 'Agendar consultas')

    patch url, params: { assistant_name: 'Joana', objective: 'Outro' }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['payload']).to include('assistant_name' => 'Joana', 'objective' => 'Agendar consultas')
    expect(VirtualClinic::Persona.find!('secretary', account: account.reload).name).to eq('Joana')
  end

  it 'does not let an agent rename the secretary' do
    create(:account_ai_profile, account: account)

    patch url, params: { assistant_name: 'Joana' }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unauthorized)
    expect(account.account_ai_profile.reload.assistant_name).to eq('Clara')
  end

  it 'is closed to an account still on the Dashboard' do
    account.update!(internal_onboarding_migrated: false)

    get url, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unauthorized)
  end
end
