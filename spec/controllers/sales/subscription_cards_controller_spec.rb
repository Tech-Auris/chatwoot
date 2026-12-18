require 'rails_helper'

RSpec.describe 'Public subscription card page', type: :request do
  include LegacyMonthlyStripeHelpers

  let(:account) { create(:account, name: 'Clínica Antiga', stripe_customer_id: 'cus_1') }
  let(:client) { instance_double(Integrations::Stripe::Client) }
  let(:path) { URI.parse(Billing::LegacySubscriptionCard.new(account: account).url).path }

  before do
    allow(Integrations::Stripe::Client).to receive(:new).and_return(client)
    allow(client).to receive(:list_subscriptions).with(customer_id: 'cus_1').and_return([monthly_subscription])
    allow(client).to receive(:open_invoices).with(subscription_id: 'sub_1').and_return([subscription_invoice, subscription_invoice(id: 'in_2')])
    Billing::DelinquencyLadder.new(account).start!(invoice: subscription_invoice, track: 'legacy_monthly')
  end

  it 'shows the clinic, the open amount and what the card will be charged' do
    get path

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('Clínica Antiga', 'R$ 1.198,00', 'é cobrado na hora', 'próximas mensalidades')
  end

  it 'opens a Stripe setup session marked with the subscription, and not as a token card' do
    allow(client).to receive(:create_setup_session).and_return(Stripe::Checkout::Session.construct_from(url: 'https://checkout.stripe.com/c/1'))

    post path

    expect(response).to redirect_to('https://checkout.stripe.com/c/1')
    expect(client).to have_received(:create_setup_session)
      .with(customer_id: 'cus_1', urls: { success: end_with("#{path}?retorno=1"), cancel: end_with(path) },
            metadata: { 'legacy_subscription_id' => 'sub_1' })
  end

  it 'tells a declined card and lets the customer try another' do
    account.billing_events.create!(event: 'legacy_card_charged', metadata: { paid: false })

    get path, params: { retorno: 1 }

    expect(response.body).to include('não foi aprovado', 'Cadastrar cartão')
  end

  it 'says the payment is being processed on the way back from Stripe' do
    get path, params: { retorno: 1 }

    expect(response.body).to include('estamos processando')
  end

  it 'has nothing to charge once the account is up to date' do
    path
    Billing::DelinquencyLadder.new(account).send(:clear_license!, subscription_invoice, nil)

    get path
    expect(response.body).to include('assinatura está em dia')

    expect { post path }.not_to raise_error
    expect(response.body).to include('assinatura está em dia')
  end

  it 'asks to try again when Stripe is down' do
    allow(client).to receive(:list_subscriptions).and_raise(Integrations::Stripe::Client::ProviderUnavailable)

    get path

    expect(response).to have_http_status(:service_unavailable)
    expect(response.body).to include('Tente de novo')
  end

  it 'refuses an expired, a tampered or another kind of token' do
    valid = path
    get valid.sub('cartao-assinatura/', 'cartao-assinatura/x')
    expect(response).to have_http_status(:not_found)

    get "/cartao-assinatura/#{account.signed_id(purpose: :other)}"
    expect(response).to have_http_status(:not_found)

    travel(16.days) { get valid }
    expect(response).to have_http_status(:not_found)
    expect(response.body).to include('Este link não vale mais')
  end
end
