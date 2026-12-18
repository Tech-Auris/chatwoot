require 'rails_helper'

RSpec.describe 'Super Admin Financial Renewal Registrations', type: :request do
  let(:client) { instance_double(Integrations::Stripe::Client, configured?: true, list_subscriptions: []) }
  let!(:account) { create(:account, name: 'Clínica Antiga', stripe_customer_id: 'cus_1') }
  let(:due_on) { LicenseRenewal.today + 30 }
  let(:registration) do
    { account_id: account.id, billing_cycle: 'annual', due_on: due_on.iso8601, payment_method: 'pix', amount_override: nil,
      items: [{ stripe_product_id: 'prod_plan', name: 'Plano Auris', kind: 'plan', quantity: 1, unit_amount: 500_000 }] }
  end

  before do
    allow(Integrations::Stripe::Client).to receive(:new).and_return(client)
    allow(client).to receive(:list_prices).and_return(Stripe::ListObject.construct_from(data: []))
    sign_in(create(:super_admin), scope: :super_admin)
  end

  it 'offers the linked accounts with no subscription and the products' do
    create(:account, stripe_customer_id: nil)
    create(:account_subscription, account: create(:account, stripe_customer_id: 'cus_2'))
    create(:license_renewal, account: create(:account, stripe_customer_id: 'cus_3'))
    products = [{ id: 'prod_plan', name: 'Plano Auris', metadata: { auris_category: 'plan' } }, { id: 'prod_prof', name: 'Extra', metadata: {} }]
    allow(client).to receive(:list_products).with(active: true).and_return(Stripe::ListObject.construct_from(data: products))

    get '/super_admin/financial/pix_renewals/registration/options'

    expect(response.parsed_body['accounts']).to eq([{ 'id' => account.id, 'name' => 'Clínica Antiga' }])
    expect(response.parsed_body['products'].pluck('kind')).to eq(%w[plan addon])
  end

  it 'suggests the data of the latest Stripe subscription' do
    line = { quantity: 2, current_period_end: Time.utc(2027, 1, 31, 1).to_i,
             price: { product: 'prod_plan', unit_amount: 500_000, recurring: { interval: 'month', interval_count: 6 } } }
    base = { status: 'active', cancel_at_period_end: false, cancel_at: nil, collection_method: 'charge_automatically' }
    old = Stripe::Subscription.construct_from(base.merge(id: 'sub_old', created: 1, status: 'canceled', items: { data: [] }))
    latest = Stripe::Subscription.construct_from(base.merge(id: 'sub_new', created: 2, items: { data: [line] }))
    allow(client).to receive(:list_subscriptions).with(customer_id: 'cus_1').and_return([old, latest])
    allow(client).to receive(:retrieve_products).with(['prod_plan']).and_return([Stripe::Product.construct_from(id: 'prod_plan', name: 'Plano')])

    get '/super_admin/financial/pix_renewals/registration/suggestion', params: { account_id: account.id }

    expect(response.parsed_body['suggestion']).to eq(
      'billing_cycle' => 'semiannual', 'due_on' => '2027-01-30', 'payment_method' => 'card', 'renewing' => true,
      'items' => [{ 'stripe_product_id' => 'prod_plan', 'name' => 'Plano', 'quantity' => 2, 'unit_amount' => 500_000 }]
    )
  end

  it 'is open to the finance team, whose access stops at the Financeiro section' do
    sign_in(create(:super_admin, super_admin_role: 'financial'), scope: :super_admin)

    get '/super_admin/financial/pix_renewals/registration/suggestion', params: { account_id: account.id }

    expect(response).to have_http_status(:success)
  end

  it 'suggests nothing for a customer with no subscription' do
    get '/super_admin/financial/pix_renewals/registration/suggestion', params: { account_id: account.id }

    expect(response.parsed_body).to eq('suggestion' => nil)
  end

  it 'previews and then registers' do
    post '/super_admin/financial/pix_renewals/registration/preview', params: registration, as: :json
    expect(response.parsed_body['preview']).to include('total' => 500_000, 'late_notices' => false)
    expect(LicenseRenewal.count).to eq(0)

    post '/super_admin/financial/pix_renewals/registration', params: registration, as: :json
    expect(response).to have_http_status(:created)
    expect(account.license_renewals.sole.due_on).to eq(due_on)
  end

  it 'answers with the reason of a refusal' do
    post '/super_admin/financial/pix_renewals/registration', params: registration.merge(due_on: '2020-01-01'), as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(response.parsed_body['error']).to include('data futura')
  end
end
