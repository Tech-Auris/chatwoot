require 'rails_helper'

RSpec.describe 'Receivables API', type: :request do
  let(:account) { create(:account, erp_enabled: true) }
  let(:base) { "/api/v1/accounts/#{account.id}/receivables" }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:headers) { agent.create_new_auth_token }
  let(:unit) { create(:clinic_unit, account: account) }
  let(:patient) { create(:patient, account: account, full_name: 'Maria Souza') }

  def create_invoice(**overrides)
    post base, params: { clinic_unit_id: unit.id, payer_kind: 'patient', patient_id: patient.id, description: 'Kit clareamento',
                         total_cents: 10_000, installments_count: 3, first_due_on: '2026-12-10' }.merge(overrides),
               headers: headers, as: :json
    response.parsed_body['payload']
  end

  it 'creates a manual invoice split monthly, the last installment taking the leftover cents' do
    invoice = create_invoice

    expect(response).to have_http_status(:ok)
    expect(invoice['installments'].map { |i| [i['due_on'], i['amount_cents']] })
      .to eq([['2026-12-10', 3_333], ['2027-01-10', 3_333], ['2027-02-10', 3_334]])
    expect(invoice).to include('payer_name' => 'Maria Souza', 'total_cents' => 10_000)
  end

  it 'lists the month with cards that add up to the list' do
    travel_to Time.zone.local(2026, 12, 20, 10) do
      create_invoice(installments_count: 1, total_cents: 20_000, first_due_on: '2026-12-10') # overdue
      paid = create_invoice(installments_count: 1, total_cents: 5_000, first_due_on: '2026-12-05')
      partial = create_invoice(installments_count: 1, total_cents: 8_000, first_due_on: '2026-12-28')
      create_invoice(installments_count: 1, total_cents: 99_000, first_due_on: '2027-01-10') # other month
      post "#{base}/installments/#{paid['installments'][0]['id']}/payments", params: { amount_cents: 5_000, payment_method: 'cash' },
                                                                             headers: headers, as: :json
      post "#{base}/installments/#{partial['installments'][0]['id']}/payments",
           params: { amount_cents: 3_000, payment_method: 'card', card_brand: 'visa' }, headers: headers, as: :json
      expect(response.parsed_body['payload']['status']).to eq('partially_paid')

      get base, params: { month: '2026-12' }, headers: headers

      body = response.parsed_body
      expect(body['payload'].pluck('status')).to eq(%w[paid overdue partially_paid])
      expect(body['summary']).to eq('to_receive_cents' => 33_000, 'received_cents' => 8_000, 'open_cents' => 5_000, 'overdue_cents' => 20_000)
      expect(body['payload'].pluck('amount_cents').sum).to eq(body['summary']['to_receive_cents'])

      get base, params: { month: '2026-12', status: 'overdue' }, headers: headers
      expect(response.parsed_body['payload'].pluck('amount_cents')).to eq([20_000])
    end
  end

  it 'refunds a payment and cancels an invoice with a reason' do
    invoice = create_invoice(installments_count: 1)
    post "#{base}/installments/#{invoice['installments'][0]['id']}/payments", params: { amount_cents: 10_000, payment_method: 'pix' },
                                                                              headers: headers, as: :json
    payment_id = response.parsed_body['payload']['installments'][0]['payments'][0]['id']

    post "#{base}/invoices/#{invoice['id']}/cancel", params: { reason: 'Desistiu' }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    post "#{base}/payments/#{payment_id}/cancel", params: { reason: 'Pix devolvido' }, headers: headers, as: :json
    expect(response.parsed_body['payload']['status']).to eq('open')

    post "#{base}/invoices/#{invoice['id']}/cancel", params: { reason: '' }, headers: headers, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    post "#{base}/invoices/#{invoice['id']}/cancel", params: { reason: 'Desistiu' }, headers: headers, as: :json
    expect(response.parsed_body['payload']).to include('status' => 'canceled', 'cancel_reason' => 'Desistiu')
    expect(ClinicPayment.find(payment_id).cancel_reason).to eq('Pix devolvido')
  end

  it "lists a patient's invoices of every month" do
    create_invoice(installments_count: 2, first_due_on: '2025-01-10')

    get base, params: { patient_id: patient.id }, headers: headers

    expect(response.parsed_body['payload'].size).to eq(2)
  end

  it 'is closed on the Free plan and to the professional login' do
    doctor = create(:user, account: account, role: :professional)
    get base, headers: doctor.create_new_auth_token
    expect(response).to have_http_status(:forbidden)

    account.update!(erp_enabled: false)
    get base, headers: headers
    expect(response).to have_http_status(:forbidden)
  end
end
