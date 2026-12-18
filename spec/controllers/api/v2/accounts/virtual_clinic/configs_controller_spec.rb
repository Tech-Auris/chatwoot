require 'rails_helper'

RSpec.describe 'Virtual clinic config API', type: :request do
  let(:account) { create(:account, virtual_clinic_enabled: true, mcp_enabled: true) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v2/accounts/#{account.id}/virtual_clinic/config" }

  it 'tells the administrator what is missing to turn the AI team on' do
    get url, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['ai_team']).to include('visible' => true, 'chat_enabled' => false, 'chat_missing' => 'openai_key')
    members = response.parsed_body.dig('ai_team', 'members').map { |member| member.slice('persona', 'name') }
    expect(members).to eq([{ 'persona' => 'secretary', 'name' => 'Clara' }, { 'persona' => 'manager', 'name' => 'Helena' },
                           { 'persona' => 'marketing', 'name' => 'Luciano' }])
    expect(response.parsed_body['ai_team']).to include('daily_question_limit' => 60, 'can_manage_settings' => true)
    expect(response.parsed_body['ai_team']).to include('plan' => 'standard', 'locks' => include('routines' => false, 'memory_edit' => false))
  end

  it 'sends the job title, the look and the unread answers of each teammate for the Equipe list' do
    thread = VirtualClinicThread.create!(account: account, user: admin, persona: :secretary, last_read_at: 1.hour.ago)
    thread.messages.create!(role: :assistant, status: :done, content: '3 faltas hoje.')

    get url, headers: admin.create_new_auth_token, as: :json

    clara = response.parsed_body.dig('ai_team', 'members').find { |member| member['persona'] == 'secretary' }
    expect(clara).to include('title' => 'Recepção', 'origin' => 'auris', 'avatar' => nil, 'unread_count' => 1)
    expect(clara['last_message']).to include('preview' => '3 faltas hoje.')
    helena = response.parsed_body.dig('ai_team', 'members').find { |member| member['persona'] == 'manager' }
    expect(helena).to include('title' => 'Gerente', 'last_message' => nil, 'unread_count' => 0)
  end

  it 'sends the art version the page puts in the art URLs' do
    allow(VirtualClinic::AssetStore).to receive(:version).and_return('1764000000')

    get url, headers: agent.create_new_auth_token, as: :json

    expect(response.parsed_body['assets_version']).to eq('1764000000')
  end

  it 'enables the AI team once the clinic has its OpenAI key' do
    allow(Integrations::Openai::KeyValidator).to receive(:valid?).and_return(true)
    create(:integrations_hook, :openai, account: account)

    get url, headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body['ai_team']).to include('visible' => true, 'chat_enabled' => true, 'chat_missing' => nil)
  end

  it 'shows agents only Clara, without talking to her or managing the team' do
    get url, headers: agent.create_new_auth_token, as: :json

    expect(response.parsed_body['ai_team']).to include('visible' => true, 'chat_enabled' => false, 'chat_missing' => nil,
                                                       'manages_team' => false, 'can_edit_layout' => false)
    members = response.parsed_body.dig('ai_team', 'members').map { |member| member.values_at('persona', 'chat_access', 'chat_enabled') }
    expect(members).to eq([['secretary', false, false]])
  end

  it 'shows agents the teammates their access profile lets them talk to' do
    allow(Integrations::Openai::KeyValidator).to receive(:valid?).and_return(true)
    create(:integrations_hook, :openai, account: account)
    profile = create(:access_profile, account: account, permissions: { 'ai_team.secretary' => true, 'ai_team.manager' => true })
    account.account_users.find_by(user: agent).update!(access_profile: profile)

    get url, headers: agent.create_new_auth_token, as: :json

    members = response.parsed_body.dig('ai_team', 'members').map { |member| member.values_at('persona', 'chat_access', 'chat_enabled') }
    expect(members).to eq([['secretary', true, true], ['manager', true, true]])
    expect(response.parsed_body['ai_team']).to include('chat_enabled' => true)
  end

  it 'hides a teammate the clinic turned off, but lists it to those who turn it back on' do
    VirtualClinicLayout.new(account: account, layout: { 'team' => { 'marketing' => { 'enabled' => false } } }).save!(validate: false)

    get url, headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body.dig('ai_team', 'members').pluck('persona')).to eq(%w[secretary manager])
    roster = response.parsed_body.dig('ai_team', 'roster').map { |member| member.values_at('persona', 'name', 'enabled', 'can_disable') }
    expect(roster).to eq([['secretary', 'Clara', true, false], ['manager', 'Helena', true, true], ['marketing', 'Luciano', false, true]])
  end

  it 'does not give agents the list to turn teammates on and off' do
    get url, headers: agent.create_new_auth_token, as: :json

    expect(response.parsed_body.dig('ai_team', 'roster')).to eq([])
  end

  it 'lists the decoration packs in season' do
    travel_to(Time.zone.local(2026, 11, 20, 12)) { get url, headers: admin.create_new_auth_token, as: :json }

    seasons = response.parsed_body.dig('ai_team', 'seasons')
    expect(seasons['active']).to eq([{ 'key' => 'christmas', 'folder' => '11_natal', 'accessory' => 'Accessory_20_Gorro_Natal', 'until' => '31/12' },
                                     { 'key' => 'party', 'folder' => '13_festa', 'until' => nil }])
    expect(seasons['folders']).to eq(%w[11_natal 12_halloween 13_festa])
  end

  it 'sends the clinic time zone as the browser names it' do
    get url, headers: agent.create_new_auth_token, as: :json
    expect(response.parsed_body.dig('ai_team', 'timezone')).to eq('America/Sao_Paulo')

    account.update!(reporting_timezone: 'Brasilia')
    get url, headers: agent.create_new_auth_token, as: :json
    expect(response.parsed_body.dig('ai_team', 'timezone')).to eq('America/Sao_Paulo')

    account.update!(reporting_timezone: 'America/Manaus')
    get url, headers: agent.create_new_auth_token, as: :json
    expect(response.parsed_body.dig('ai_team', 'timezone')).to eq('America/Manaus')
  end

  it 'is refused when the account is not released' do
    account.update!(virtual_clinic_enabled: false)

    get url, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unauthorized)
  end
end
