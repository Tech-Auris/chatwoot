require 'rails_helper'

RSpec.describe 'Ticket approval setting API', type: :request do
  let(:account) { create(:account) }
  let(:administrator) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:url) { "/api/v1/accounts/#{account.id}/ticket_approval" }

  it 'lets a manager turn it on' do
    manager = create(:user, account: account, role: :manager)

    patch url, params: { enabled: true }, headers: manager.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
    expect(account.reload.ticket_approval_required).to be(true)
    expect(response.parsed_body['settings']['ticket_approval_required']).to be(true)
  end

  it 'does not turn on without a manager or someone holding "Approve tickets"' do
    patch url, params: { enabled: true }, headers: administrator.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(account.reload.ticket_approval_required).to be_nil
  end

  it 'turns on when an agent holds "Approve tickets"' do
    profile = create(:access_profile, account: account, base_role: 'agent', permissions: { 'tickets.approve' => true })
    agent.account_users.find_by(account: account).update!(access_profile: profile)

    patch url, params: { enabled: true }, headers: administrator.create_new_auth_token, as: :json

    expect(response).to have_http_status(:success)
  end

  it 'turns off without touching the pending tickets' do
    account.update!(ticket_approval_required: true)
    ticket = create(:ticket, account: account, approval_status: :pending)

    expect do
      patch url, params: { enabled: false }, headers: administrator.create_new_auth_token, as: :json
    end.not_to have_enqueued_job(Integrations::Clickup::CreateTaskJob)

    expect(account.reload.ticket_approval_required).to be(false)
    expect(ticket.reload).to be_approval_pending
  end

  it 'forbids agents' do
    patch url, params: { enabled: true }, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unauthorized)
  end
end
