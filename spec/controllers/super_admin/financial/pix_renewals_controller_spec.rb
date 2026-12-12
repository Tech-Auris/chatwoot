require 'rails_helper'

RSpec.describe 'Super Admin Financial Renewals', type: :request do
  let(:super_admin) { create(:super_admin) }
  let(:client) { instance_double(Integrations::Stripe::Client, configured?: true) }
  let(:account) { create(:account, name: 'Clínica Cinco', stripe_customer_id: 'cus_1') }
  let(:quote) do
    create(:sales_quote, status: :converted, payment_method: :pix, billing_cycle: :monthly,
                         total_amount: 89_700, company_name: 'Clínica Cinco', account: account)
  end

  before do
    allow(Integrations::Stripe::Client).to receive(:new).and_return(client)
    sign_in(super_admin, scope: :super_admin)
  end

  describe 'GET /super_admin/financial/pix_renewals' do
    it 'renders the screen' do
      get '/super_admin/financial/pix_renewals'

      expect(response).to have_http_status(:success)
      expect(response.body).to include('FinancialPixRenewalsIndex')
    end
  end

  describe 'GET /super_admin/financial/pix_renewals/data' do
    let!(:due_soon) { create(:license_renewal, account: account, sales_quote: quote, due_on: 3.days.from_now.to_date) }
    let!(:overdue) { create(:license_renewal, account: account, sales_quote: quote, due_on: 2.days.ago.to_date, status: :invoiced) }
    let!(:settled) { create(:license_renewal, account: account, sales_quote: quote, due_on: 1.month.ago.to_date, status: :paid, paid_at: 1.month.ago) }

    it 'lists the open periods by due date and counts what needs attention' do
      get '/super_admin/financial/pix_renewals/data'

      expect(response.parsed_body['renewals'].pluck('id')).to eq([overdue.id, due_soon.id])
      expect(response.parsed_body['meta']).to include('alert_count' => 2, 'overdue_count' => 1, 'alert_window_days' => 15)
    end

    it 'flags what is late and what is about to come due' do
      get '/super_admin/financial/pix_renewals/data'

      rows = response.parsed_body['renewals'].index_by { |row| row['id'] }
      expect(rows[overdue.id]).to include('overdue' => true)
      expect(rows[due_soon.id]).to include('overdue' => false, 'alerting' => true,
                                           'reference_month' => 3.days.from_now.strftime('%m/%Y'))
    end

    it 'lists only the late periods on the overdue tab' do
      get '/super_admin/financial/pix_renewals/data', params: { status: 'overdue' }

      expect(response.parsed_body['renewals'].pluck('id')).to eq([overdue.id])
    end

    it 'keeps the settled periods out of the open tab' do
      get '/super_admin/financial/pix_renewals/data', params: { status: 'paid' }

      expect(response.parsed_body['renewals'].pluck('id')).to eq([settled.id])
    end

    # Everything settled outside Stripe waits here: a PIX at Banco Inter and a
    # card in instalments through the AsaaS link.
    it 'lists the sales still waiting for their first payment' do
      pix = create(:sales_quote, status: :signed, payment_method: :pix, billing_cycle: :annual,
                                 company_name: 'Clínica Nova', total_amount: 50_000)
      asaas = create(:sales_quote, status: :signed, payment_method: :card, billing_cycle: :annual,
                                   company_name: 'Clínica Parcelada', total_amount: 90_000)

      get '/super_admin/financial/pix_renewals/data'

      expect(response.parsed_body['awaiting_first_payment'].pluck('id')).to contain_exactly(pix.id, asaas.id)
    end

    # The monthly card sale is a Stripe subscription, and Stripe confirms it
    # through the webhook — it has no business on a manual list.
    it 'leaves the monthly card sale out of it' do
      create(:sales_quote, status: :signed, payment_method: :card, billing_cycle: :monthly, company_name: 'Mensal')

      get '/super_admin/financial/pix_renewals/data'

      expect(response.parsed_body['awaiting_first_payment']).to be_empty
    end
  end

  describe 'actions on a period' do
    let(:renewal) { create(:license_renewal, account: account, sales_quote: quote, due_on: 4.days.from_now.to_date) }

    it 'issues the invoice' do
      allow(client).to receive(:create_invoice).and_return(Struct.new(:id, :hosted_invoice_url).new('in_1', 'https://invoice.stripe.com/x'))

      post "/super_admin/financial/pix_renewals/#{renewal.id}/invoice"

      expect(response.parsed_body['renewal']).to include('status' => 'invoiced')
    end

    it 'writes the invoice off and opens the next period' do
      renewal.update!(status: :invoiced, stripe_invoice_id: 'in_1')
      allow(client).to receive(:pay_invoice_out_of_band)

      post "/super_admin/financial/pix_renewals/#{renewal.id}/pay", params: { paid_via: 'inter' }

      expect(response.parsed_body['renewal']).to include('status' => 'paid', 'paid_via' => 'inter')
      expect(LicenseRenewal.status_pending.last.due_on).to eq(renewal.due_on + 1.month)
    end

    it 'answers with the reason when the period cannot move' do
      renewal.update!(status: :paid, paid_at: 1.day.ago)

      post "/super_admin/financial/pix_renewals/#{renewal.id}/pay", params: { paid_via: 'inter' }

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to match(/não está em aberto/)
    end

    it 'cancels the renewal with the reason and suspends the account at once' do
      post "/super_admin/financial/pix_renewals/#{renewal.id}/cancel", params: { reason: 'Cliente desistiu' }

      expect(renewal.reload).to have_attributes(status: 'cancelled', cancel_reason: 'Cliente desistiu')
      expect(account.reload.status).to eq('suspended')
      expect(response.parsed_body['renewal']['history'].first).to include('event' => 'renewal_cancelled')
    end

    it 'asks for the reason of a cancellation' do
      post "/super_admin/financial/pix_renewals/#{renewal.id}/cancel"

      expect(response).to have_http_status(:unprocessable_entity)
      expect(renewal.reload.status).to eq('pending')
    end

    it 'releases the boleto for this renewal' do
      post "/super_admin/financial/pix_renewals/#{renewal.id}/enable_option", params: { option: 'boleto' }

      expect(response.parsed_body['renewal']).to include('boleto_enabled' => true, 'card_recurring_enabled' => false)
    end

    it 'records the negotiated amount with its reason' do
      post "/super_admin/financial/pix_renewals/#{renewal.id}/adjust_amount", params: { amount: 700_000, reason: 'Cliente antigo' }

      expect(renewal.reload).to have_attributes(amount_override: 700_000, override_reason: 'Cliente antigo')
      expect(response.parsed_body['renewal']).to include('amount' => 700_000)
    end
  end

  describe 'POST /super_admin/financial/pix_renewals/register_sale' do
    let(:waiting) do
      create(:sales_quote, status: :signed, payment_method: :pix, billing_cycle: :annual,
                           total_amount: 900_000, company_name: 'Clínica Nova', prospect_email: 'nova@exemplo.com')
    end

    before do
      allow(client).to receive_messages(create_customer: Struct.new(:id).new('cus_9'), create_invoice: Struct.new(:id).new('in_9'))
      allow(client).to receive(:update_customer)
      allow(client).to receive(:list_tax_ids).and_return(Struct.new(:data).new([]))
      allow(client).to receive(:pay_invoice_out_of_band)
    end

    it 'settles the sale, creates the account and opens the first renewal' do
      post '/super_admin/financial/pix_renewals/register_sale', params: { sales_quote_id: waiting.id, paid_via: 'asaas' }

      expect(response).to have_http_status(:created)
      expect(response.parsed_body['account_name']).to eq('Clínica Nova')
      expect(response.parsed_body['renewal']['due_on']).to eq((Date.current + 12.months).to_s)
      expect(waiting.reload.status).to eq('converted')
    end
  end

  it 'refuses an anonymous visitor' do
    sign_out(:super_admin)

    get '/super_admin/financial/pix_renewals/data'

    expect(response).to have_http_status(:redirect)
  end
end
