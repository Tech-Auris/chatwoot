require 'rails_helper'

RSpec.describe 'Virtual clinic pending actions API', type: :request do
  let(:account) { create(:account, virtual_clinic_enabled: true, mcp_enabled: true) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:conversation) { create(:conversation, account: account) }
  let(:url) { "/api/v2/accounts/#{account.id}/virtual_clinic/pending_actions" }
  let(:params) { { 'conversa' => conversation.display_id, 'texto' => 'Lembrete', 'quando' => 2.days.from_now.iso8601 } }
  let!(:pending) do
    account.virtual_clinic_pending_actions.create!(user: admin, agent_key: 'secretary', action_key: 'agendar_mensagem',
                                                   params: params, original_params: params, reason: 'Pediu lembrete')
  end

  def token_for(user = admin)
    get url, headers: user.create_new_auth_token, as: :json
    response.parsed_body['pending_actions'].find { |item| item['id'] == pending.id }['token']
  end

  def approve(token, user: admin, **extra)
    post "#{url}/#{pending.id}/approve", params: { token: token, **extra }, headers: user.create_new_auth_token, as: :json
  end

  before do
    allow(Integrations::Openai::KeyValidator).to receive(:valid?).and_return(true)
    create(:integrations_hook, :openai, account: account)
  end

  context 'when the account is on Free' do
    before { allow(VirtualClinic::Plan).to receive(:standard?).and_return(false) }

    it 'refuses with plan_required' do
      get url, headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:forbidden)
      expect(response.parsed_body['error']).to eq('plan_required')
    end
  end

  context 'when the account is on Padrão' do
    before { allow(VirtualClinic::Plan).to receive(:standard?).and_return(true) }

    it 'lists what waits for approval, with what changes and on whom' do
      get url, headers: admin.create_new_auth_token, as: :json

      item = response.parsed_body['pending_actions'].first
      expect(item).to include('id' => pending.id, 'status' => 'pending', 'reason' => 'Pediu lembrete', 'fields' => %w[texto quando])
      expect(item['target']).to include("##{conversation.display_id}")
      expect(item['token']).to be_present
    end

    it 'runs the action once, with the saved values, and audits who approved' do
      token = token_for
      approve(token)

      expect(response.parsed_body['status']).to eq('executed')
      expect(conversation.scheduled_messages.pluck(:content)).to eq(['Lembrete'])
      approve(token)
      expect(response).to have_http_status(:unprocessable_entity)
      expect(conversation.scheduled_messages.count).to eq(1)
      expect(account.virtual_clinic_audit_logs.find_by(action: 'action_executed')).to have_attributes(user_id: admin.id)
    end

    it 'runs the edited version and keeps the original in the audit' do
      approve(token_for, params: { texto: 'Lembrete editado', conversa: 999_999 })

      expect(conversation.scheduled_messages.pluck(:content)).to eq(['Lembrete editado'])
      audit = account.virtual_clinic_audit_logs.find_by(action: 'action_executed')
      expect(audit.details).to include('edited' => true, 'original_params' => hash_including('texto' => 'Lembrete'))
    end

    it 'does nothing with a wrong token' do
      approve('forged')

      expect(response).to have_http_status(:unprocessable_entity)
      expect(pending.reload).to be_pending
    end

    it 'refuses the request' do
      post "#{url}/#{pending.id}/refuse", params: { token: token_for }, headers: admin.create_new_auth_token, as: :json

      expect(pending.reload).to have_attributes(status: 'refused', decided_by_id: admin.id)
      expect(conversation.scheduled_messages).to be_empty
    end

    it 'does not let the person approve what their profile does not allow' do
      agent = create(:user, account: account, role: :agent)
      pending.update!(user: agent)

      approve(token_for(agent), user: agent)

      expect(response).to have_http_status(:unprocessable_entity)
      expect(pending.reload).to be_pending
    end

    it 'does not show nor decide the requests of someone else' do
      other = create(:user, account: account, role: :administrator)

      post "#{url}/#{pending.id}/approve", params: { token: 'x' }, headers: other.create_new_auth_token, as: :json

      expect(response).to have_http_status(:not_found)
    end
  end
end
