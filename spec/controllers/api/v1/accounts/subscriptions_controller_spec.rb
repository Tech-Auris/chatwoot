require 'rails_helper'

RSpec.describe 'Subscription (Minha assinatura) API', type: :request do
  let(:account) { create(:account) }
  let!(:manager) { create(:user, account: account, role: :manager) }
  let!(:agent) { create(:user, account: account, role: :agent) }
  let(:base_url) { "/api/v1/accounts/#{account.id}/subscription" }

  before do
    subscription = create(:account_subscription, account: account, billing_cycle: 'annual', cycle_started_on: Date.new(2026, 11, 15))
    subscription.items.create!(name: 'Plano Auris', kind: 'plan', quantity: 1, unit_amount: 972_000)
  end

  it 'refuses agents' do
    get base_url, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unauthorized)
  end

  it 'shows the plan, its items and the renewal to a manager' do
    travel_to Date.new(2026, 12, 10) do
      get base_url, headers: manager.create_new_auth_token, as: :json
    end

    expect(response).to have_http_status(:success)
    body = response.parsed_body
    expect(body['subscription']).to include('billing_cycle' => 'annual', 'renews_on' => '2027-11-15', 'cycle_amount' => 972_000)
    expect(body['subscription']['items'].first).to include('name' => 'Plano Auris', 'quantity' => 1)
    expect(body['pending']).to include('invoices' => [], 'renewals' => [], 'orders' => [])
  end

  it 'answers with the reason when the order cannot be placed' do
    post "#{base_url}/orders", params: { kind: 'recurring', items: [] }, headers: manager.create_new_auth_token, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to be_present
  end

  it 'shows only orders of the account' do
    order = create(:upgrade_order, account: account)
    other = create(:upgrade_order)

    get "#{base_url}/orders/#{order.id}", headers: manager.create_new_auth_token, as: :json
    expect(response.parsed_body).to include('id' => order.id, 'status' => 'pending')

    get "#{base_url}/orders/#{other.id}", headers: manager.create_new_auth_token, as: :json
    expect(response).to have_http_status(:not_found)
  end
end
