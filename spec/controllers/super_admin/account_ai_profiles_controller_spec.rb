require 'rails_helper'

RSpec.describe 'Super Admin clinic AI assistant', type: :request do
  let(:super_admin) { create(:super_admin) }
  let(:account) { create(:account) }

  before { sign_in(super_admin, scope: :super_admin) }

  it 'adds the assistant from the account page and goes back to it' do
    get "/super_admin/accounts/#{account.id}"
    expect(response.body).to include("/super_admin/account_ai_profiles/new?account_id=#{account.id}")

    post '/super_admin/account_ai_profiles', params: {
      account_ai_profile: {
        account_id: account.id, assistant_name: 'Clara', restrictions_text: "NUNCA dar diagnóstico\nSEMPRE confirmar", languages_text: 'pt-BR'
      }
    }

    expect(response).to redirect_to("/super_admin/accounts/#{account.id}")
    expect(account.reload.account_ai_profile.restrictions).to eq(['NUNCA dar diagnóstico', 'SEMPRE confirmar'])
  end

  it 'lists the tools of the account with links to edit them' do
    tool = create(:account_ai_tool, account: account, ai_tool: create(:ai_tool, name: 'Agenda'))

    get "/super_admin/accounts/#{account.id}"

    expect(response.body).to include("/super_admin/account_ai_tools/#{tool.id}/edit")
  end

  it 'renders the forms and the tool catalog' do
    create(:ai_tool, name: 'Agenda')

    get "/super_admin/account_ai_profiles/new?account_id=#{account.id}"
    expect(response).to have_http_status(:success)
    get "/super_admin/account_ai_tools/new?account_id=#{account.id}"
    expect(response).to have_http_status(:success)
    get '/super_admin/ai_tools'
    expect(response.body).to include('Agenda')
  end
end
