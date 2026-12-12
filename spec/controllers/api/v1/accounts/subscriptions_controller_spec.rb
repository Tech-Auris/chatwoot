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

  describe 'AI tokens' do
    let(:stripe) { instance_double(Integrations::Stripe::Client) }

    before do
      account.update!(stripe_customer_id: 'cus_1', token_payment_method: :card, token_payment_method_id: 'pm_1')
      allow(Integrations::Stripe::Client).to receive(:new).and_return(stripe)
      allow(stripe).to receive(:list_invoices).and_return(Stripe::ListObject.construct_from(data: []))
      allow(stripe).to receive(:retrieve_payment_method).with('pm_1')
                                                        .and_return(Stripe::PaymentMethod.construct_from(card: { brand: 'visa', last4: '4242' }))
    end

    it 'shows the token invoice with its report, due date, AI shutoff date and the card' do
      account.token_invoices.create!(stripe_invoice_id: 'in_1', period: '2026-11', amount: 81_240, due_on: Date.new(2026, 12, 5),
                                     hosted_invoice_url: 'https://invoice.stripe.com/in_1',
                                     items: [{ category: 'text', quantity: 9820, amount: 58_920 }])

      travel_to(Time.zone.parse('2026-12-07 10:00 -03:00')) { get base_url, headers: manager.create_new_auth_token, as: :json }

      invoice = response.parsed_body['token_invoices'].first
      expect(invoice).to include('period' => '2026-11', 'amount' => 81_240, 'messages' => 9820, 'due_on' => '2026-12-05',
                                 'ai_off_on' => '2026-12-11', 'overdue' => true, 'status' => 'open')
      expect(invoice['items']).to eq([{ 'category' => 'text', 'quantity' => 9820, 'amount' => 58_920 }])
      expect(response.parsed_body['token_payment']).to include('method' => 'card', 'card' => 'Visa final 4242')
    end

    it 'opens the Stripe page to save the card, tied to the account' do
      expect(stripe).to receive(:create_setup_session)
        .with(hash_including(customer_id: 'cus_1', metadata: { account_id: account.id }))
        .and_return(Stripe::Checkout::Session.construct_from(url: 'https://checkout.stripe.com/c/setup'))

      post "#{base_url}/token_card", headers: manager.create_new_auth_token, as: :json

      expect(response.parsed_body).to eq('url' => 'https://checkout.stripe.com/c/setup')
    end

    it 'does not let agents open it' do
      post "#{base_url}/token_card", headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unauthorized)
    end
  end
end
