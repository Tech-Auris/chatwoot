require 'rails_helper'

RSpec.describe 'Virtual clinic threads API', type: :request do
  let(:account) { create(:account, virtual_clinic_enabled: true, mcp_enabled: true) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v2/accounts/#{account.id}/virtual_clinic/threads/secretary" }

  before do
    allow(Integrations::Openai::KeyValidator).to receive(:valid?).and_return(true)
    create(:integrations_hook, :openai, account: account)
  end

  it 'opens the conversation with the persona' do
    get url, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['persona']).to include('persona' => 'secretary', 'name' => 'Clara')
    expect(response.parsed_body['messages']).to eq([])
  end

  it 'marks the conversation as read when it opens and when an answer arrives while open' do
    freeze_time do
      get url, headers: admin.create_new_auth_token, as: :json
      thread = VirtualClinicThread.find(response.parsed_body['thread_id'])
      expect(thread.last_read_at).to eq(Time.current)

      travel 1.minute
      post "#{url}/read", headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)
      expect(thread.reload.last_read_at).to eq(Time.current)
    end
  end

  it 'stores the question, a pending answer and queues the AI' do
    expect do
      post "#{url}/messages", params: { content: 'Quem você está atendendo agora?' }, headers: admin.create_new_auth_token, as: :json
    end.to have_enqueued_job(VirtualClinic::AnswerJob)

    roles = response.parsed_body['messages'].map { |message| message.values_at('role', 'status') }
    expect(roles).to eq([%w[user done], %w[assistant pending]])
  end

  it 'refuses questions over the daily limit the clinic set' do
    account.update!(settings: account.settings.merge(VirtualClinic::QuestionLimit::SETTING => 1))
    2.times { post "#{url}/messages", params: { content: 'Oi' }, headers: admin.create_new_auth_token, as: :json }

    expect(response).to have_http_status(:too_many_requests)
  end

  it 'starts a new conversation on reset' do
    get url, headers: admin.create_new_auth_token, as: :json
    first_thread = response.parsed_body['thread_id']

    post "#{url}/reset", headers: admin.create_new_auth_token, as: :json

    expect(response.parsed_body['thread_id']).not_to eq(first_thread)
  end

  it 'gives the live status of the AI team' do
    get "/api/v2/accounts/#{account.id}/virtual_clinic/status", headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.dig('secretary', 'active_conversations')).to eq(0)
    expect(response.parsed_body.dig('manager', 'month')).to include('leads', 'appointments')
  end

  it 'does not open the conversation with a teammate the clinic turned off, nor give its status' do
    VirtualClinicLayout.new(account: account, layout: { 'team' => { 'marketing' => { 'enabled' => false } } }).save!(validate: false)

    get "/api/v2/accounts/#{account.id}/virtual_clinic/threads/marketing", headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:not_found)

    get "/api/v2/accounts/#{account.id}/virtual_clinic/status", headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body.keys).not_to include('marketing')
  end

  it 'gives agents only the status of the teammates they see' do
    get "/api/v2/accounts/#{account.id}/virtual_clinic/status", headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.keys).to eq(['secretary'])
  end

  it 'gives the live status even before the clinic sets its OpenAI key' do
    account.hooks.where(app_id: 'openai').delete_all

    get "/api/v2/accounts/#{account.id}/virtual_clinic/status", headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body['secretary']).to include('on_duty' => false, 'off_duty_reason' => 'ai_not_found')
  end

  it 'is refused to agents' do
    get url, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unauthorized)
  end

  context 'when the access profile of the agent lets them talk to Clara' do
    before do
      profile = create(:access_profile, account: account, permissions: { 'ai_team.secretary' => true })
      account.account_users.find_by(user: agent).update!(access_profile: profile)
    end

    it 'opens Clara but not Helena' do
      get url, headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:ok)

      get "/api/v2/accounts/#{account.id}/virtual_clinic/threads/manager", headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unauthorized)
    end
  end

  it 'is refused to a manager whose profile takes the teammate away' do
    manager = create(:user, account: account, role: :manager)
    profile = create(:access_profile, account: account, base_role: :manager, permissions: { 'ai_team.secretary' => false })
    account.account_users.find_by(user: manager).update!(access_profile: profile)

    get url, headers: manager.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unauthorized)
  end

  it 'lets only the administrator change the daily limit' do
    settings_url = "/api/v2/accounts/#{account.id}/virtual_clinic/settings"
    patch settings_url, params: { daily_question_limit: 100 }, headers: admin.create_new_auth_token, as: :json
    expect(account.reload.settings[VirtualClinic::QuestionLimit::SETTING]).to eq(100)

    patch settings_url, params: { daily_question_limit: '' }, headers: admin.create_new_auth_token, as: :json
    expect(VirtualClinic::QuestionLimit.for(account.reload)).to be_nil
  end

  it 'stops the answer being written' do
    thread = VirtualClinicThread.current_for(account: account, user: admin, persona: 'secretary')
    answer = thread.messages.create!(role: :assistant, status: :pending)

    post "#{url}/stop", params: { message_id: answer.id }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(VirtualClinic::Stop.requested?(answer.id)).to be(true)
  ensure
    Redis::Alfred.delete(VirtualClinic::Stop.key(answer.id)) if answer
  end

  it 'does not stop an answer of someone else' do
    thread = VirtualClinicThread.current_for(account: account, user: agent, persona: 'secretary')
    answer = thread.messages.create!(role: :assistant, status: :pending)

    post "#{url}/stop", params: { message_id: answer.id }, headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:not_found)
    expect(VirtualClinic::Stop.requested?(answer.id)).to be(false)
  end
end
