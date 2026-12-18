require 'rails_helper'

RSpec.describe 'Super Admin commercial offers', type: :request do
  let(:super_admin) { create(:super_admin, name: 'Gustavo') }
  let(:base) { '/super_admin/commercial/offers' }
  let(:account) { create(:account, name: 'Clínica Exemplo') }
  let(:catalog) { instance_double(Billing::UpgradeCatalog) }
  let(:channel) do
    { stripe_product_id: 'prod_channel', stripe_price_id: 'price_channel_6m', name: 'Canal extra', kind: 'recurring', unit_amount: 60_000 }
  end
  let(:offer_params) do
    { account_id: account.id, validity_days: 15,
      recurring: [{ price_id: 'price_channel_6m', quantity: 1, adjustment: { kind: 'percent', value: 20, reason: 'Fechamento até sexta' } }] }
  end

  before do
    travel_to Date.new(2026, 12, 10)
    sign_in(super_admin, scope: :super_admin)
    subscription = create(:account_subscription, account: account, billing_cycle: 'semiannual', cycle_started_on: Date.new(2026, 9, 15))
    subscription.items.create!(name: 'Plano Auris', kind: 'plan', quantity: 1, unit_amount: 300_000, stripe_product_id: 'prod_plan')
    allow(Billing::UpgradeCatalog).to receive(:new).and_return(catalog)
    allow(catalog).to receive_messages(items: [channel], find: nil)
    allow(catalog).to receive(:find).with('price_channel_6m').and_return(channel)
  end

  it 'renders the page' do
    get base

    expect(response).to have_http_status(:ok)
    expect(response.body).to include('CommercialOffers')
  end

  it 'finds the customer by name or Account ID and shows what they have today' do
    get "#{base}/accounts", params: { q: account.id.to_s }, as: :json
    expect(response.parsed_body['accounts']).to eq([{ 'id' => account.id, 'name' => 'Clínica Exemplo' }])

    get "#{base}/customer", params: { account_id: account.id }, as: :json
    expect(response.parsed_body['subscription']).to include('billing_cycle' => 'semiannual', 'renews_on' => '2027-03-15',
                                                            'months_remaining' => 3, 'items' => [{ 'name' => 'Plano Auris', 'quantity' => 1 }])
  end

  it 'creates the offer priced on the server and records who adjusted it, how much and why' do
    post base, params: { offer: offer_params.merge(amount: 1) }, as: :json

    expect(response).to have_http_status(:created)
    offer = CommercialOffer.sole
    expect(offer).to have_attributes(amount: 24_000, pix_amount: 23_400, created_by: super_admin, status: 'sent')
    expect(offer.expires_at.to_date).to eq(Date.new(2026, 12, 25))
    expect(response.parsed_body.dig('offer', 'public_url')).to include("/oferta/#{offer.public_token}")
    expect(account.billing_events.find_by(event: 'offer_adjustment').metadata)
      .to include('item' => 'Canal extra', 'list_amount' => 30_000, 'amount' => 24_000, 'reason' => 'Fechamento até sexta', 'by' => 'Gustavo')
  end

  it 'refuses an adjustment without a reason' do
    offer_params[:recurring].first[:adjustment][:reason] = ''

    post base, params: { offer: offer_params }, as: :json

    expect(response).to have_http_status(:unprocessable_entity)
    expect(CommercialOffer.count).to eq(0)
  end

  it 'previews without saving and cancels a sent offer' do
    post "#{base}/preview", params: { offer: offer_params }, as: :json
    expect(response.parsed_body).to include('amount' => 24_000, 'pix_amount' => 23_400, 'max_installments' => 3)
    expect(CommercialOffer.count).to eq(0)

    offer = create(:commercial_offer, account: account)
    post "#{base}/#{offer.id}/cancel", as: :json
    expect(offer.reload).to be_status_cancelled
  end
end
