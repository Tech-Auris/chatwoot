require 'rails_helper'

RSpec.describe 'Super Admin Financial Price Adjustments', type: :request do
  include StripeBillingHelpers

  let(:super_admin) { create(:super_admin) }
  let(:client) { instance_double(Integrations::Stripe::Client, configured?: true) }
  let(:sorriso) { create(:account, name: 'Sorriso Vivo', stripe_customer_id: 'cus_1') }
  let(:odonto) { create(:account, name: 'Odonto Prime', stripe_customer_id: 'cus_2') }
  let(:subscriptions) do
    [
      stripe_subscription(id: 'sub_1', customer: 'cus_1', lines: [stripe_line(id: 'si_plan', product: 'prod_plan', unit_amount: 45_000)]),
      stripe_subscription(id: 'sub_2', customer: 'cus_2', lines: [stripe_line(id: 'si_all', product: 'prod_custom', unit_amount: 38_000)])
    ]
  end
  let(:params) do
    { stripe_product_id: 'prod_plan', product_name: 'Plano Auris', old_unit_amount: 50_000, new_unit_amount: 55_000,
      currency: 'brl', effective_on: '2027-02-01' }
  end

  before do
    travel_to(Time.zone.parse('2026-12-07 12:00 -03:00'))
    sorriso
    odonto
    allow(Integrations::Stripe::Client).to receive(:new).and_return(client)
    allow(client).to receive_messages(list_subscriptions: subscriptions, retrieve_products: [stripe_product('prod_custom', 'Auris completo')])
    sign_in(super_admin, scope: :super_admin)
  end

  it 'renders the screen with URLs that route' do
    get '/super_admin/financial/price_adjustments'

    props = JSON.parse(Nokogiri::HTML(response.body).at_css('#app')['data-props'])
    expect(response.body).to include('FinancialPriceAdjustmentsIndex')
    expect(Rails.application.routes.recognize_path(URI.parse(props['create_url']).path, method: :post))
      .to include(controller: 'super_admin/financial/price_adjustments', action: 'create')
    expect(Rails.application.routes.recognize_path("#{URI.parse(props['cancel_url']).path}/1/cancel", method: :post))
      .to include(action: 'cancel', id: '1')
  end

  it 'lists the monthly products with their table price and the earliest date' do
    monthly = Stripe::Product.construct_from(
      id: 'prod_plan', name: 'Plano Auris',
      default_price: { object: 'price', unit_amount: 50_000, currency: 'brl', recurring: { interval: 'month' } }
    )
    yearly = Stripe::Product.construct_from(
      id: 'prod_year', name: 'Anual',
      default_price: { object: 'price', unit_amount: 500_000, currency: 'brl', recurring: { interval: 'year' } }
    )
    allow(client).to receive(:list_products).with(active: true).and_return(Struct.new(:data).new([monthly, yearly]))

    get '/super_admin/financial/price_adjustments/data', as: :json

    expect(response.parsed_body['products']).to eq([{ 'id' => 'prod_plan', 'name' => 'Plano Auris', 'unit_amount' => 50_000, 'currency' => 'brl' }])
    expect(response.parsed_body['earliest_effective_on']).to eq('2027-01-06')
  end

  it 'previews each customer, flagging what needs review' do
    post '/super_admin/financial/price_adjustments/preview', params: params.slice(:stripe_product_id, :old_unit_amount, :new_unit_amount), as: :json

    rows = response.parsed_body['rows'].index_by { |row| row['account_name'] }
    expect(rows['Sorriso Vivo']).to include('state' => 'ok', 'old_amount' => 45_000, 'new_amount' => 49_500)
    expect(rows['Odonto Prime']).to include('state' => 'review', 'new_amount' => 41_800)
  end

  describe 'POST create' do
    it 'refuses while a review row has no value' do
      post '/super_admin/financial/price_adjustments', params: params, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to include('Odonto Prime')
      expect(PriceAdjustment.count).to eq(0)
    end

    it 'refuses a date less than 30 days ahead' do
      post '/super_admin/financial/price_adjustments', params: params.merge(effective_on: '2027-01-05'), as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(PriceAdjustment.count).to eq(0)
    end

    it 'schedules with the reviewed value, recording who did it' do
      overrides = { sub_2: { new_amount: 41_800, stripe_subscription_item_id: 'si_all' } }

      post '/super_admin/financial/price_adjustments', params: params.merge(overrides: overrides), as: :json

      expect(response).to have_http_status(:created)
      adjustment = PriceAdjustment.last
      expect(adjustment).to have_attributes(created_by: super_admin, notify_on: Date.new(2027, 1, 2), status: 'scheduled')
      expect(adjustment.items.map { |item| [item.account_id, item.old_amount, item.new_amount, item.status] })
        .to contain_exactly([sorriso.id, 45_000, 49_500, 'pending'], [odonto.id, 38_000, 41_800, 'pending'])
      # Both subscriptions bill on the 1st, the same day the new value starts.
      expect(adjustment.items.map(&:first_invoice_on).uniq).to eq([Date.new(2027, 2, 1)])
      expect(Billing::PriceAdjustmentJob).not_to have_been_enqueued
    end

    it 'records a customer left out of the raise' do
      post '/super_admin/financial/price_adjustments', params: params.merge(overrides: { sub_2: { excluded: true } }), as: :json

      expect(PriceAdjustment.last.items.find_by(account: odonto)).to have_attributes(status: 'excluded', new_amount: nil)
    end

    it 'sends the e-mails right away when scheduled exactly 30 days ahead' do
      post '/super_admin/financial/price_adjustments',
           params: params.merge(effective_on: '2027-01-06', overrides: { sub_2: { excluded: true } }), as: :json

      expect(Billing::PriceAdjustmentJob).to have_been_enqueued
    end
  end

  describe 'POST cancel' do
    let(:adjustment) do
      PriceAdjustment.create!(params.except(:effective_on).merge(effective_on: Date.new(2027, 2, 1)))
    end

    it 'cancels freely before the e-mails' do
      post "/super_admin/financial/price_adjustments/#{adjustment.id}/cancel", as: :json

      expect(adjustment.reload).to have_attributes(status: 'cancelled', cancelled_at: be_present)
    end

    it 'asks for confirmation once the customers were told' do
      adjustment.update!(status: :notified)

      post "/super_admin/financial/price_adjustments/#{adjustment.id}/cancel", as: :json
      expect(response).to have_http_status(:conflict)
      expect(adjustment.reload).to be_status_notified

      post "/super_admin/financial/price_adjustments/#{adjustment.id}/cancel", params: { confirm: true }, as: :json
      expect(adjustment.reload).to be_status_cancelled
    end

    it 'does not cancel an applied adjustment' do
      adjustment.update!(status: :applied)

      post "/super_admin/financial/price_adjustments/#{adjustment.id}/cancel", as: :json

      expect(response).to have_http_status(:unprocessable_entity)
    end
  end
end
