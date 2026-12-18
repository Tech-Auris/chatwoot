require 'rails_helper'

RSpec.describe 'Patient proposal page', type: :request do
  let(:account) { create(:account, erp_enabled: true, name: 'Clínica Sorriso') }
  let(:quote) { create(:quote, account: account, status: :sent) }

  # The attempt counter lives in Redis and survives between examples.
  before { Redis::Alfred.with { |conn| conn.keys('quote_attempts/*').each { |key| conn.del(key) } } }

  def unlock(digits = '4321')
    post "/q/#{quote.public_token}/unlock", params: { phone_last4: digits }
  end

  it 'asks for the last 4 digits before showing anything, with the clinic name' do
    get "/q/#{quote.public_token}"

    expect(response.body).to include('Clínica Sorriso', '4 últimos dígitos')
    expect(response.body).not_to include('Consulta')
    expect(quote.reload).to be_sent
  end

  it 'opens with the right digits and marks the proposal viewed' do
    unlock
    follow_redirect!

    expect(response.body).to include('Consulta', 'R$ 300,00')
    expect(response.body).not_to include('AurisChat')
    expect(quote.reload).to be_viewed
    expect(quote.viewed_at).to be_present
  end

  it 'refuses wrong digits and stops answering after too many attempts' do
    unlock('0000')
    expect(response).to have_http_status(:unauthorized)

    9.times { unlock('0000') }
    unlock
    expect(response).to have_http_status(:too_many_requests)
  end

  it 'lets the patient approve' do
    unlock
    post "/q/#{quote.public_token}/approve"

    expect(quote.reload).to be_approved
    expect(quote.approved_via).to eq('patient_link')
  end

  it 'does not approve an expired proposal' do
    quote.update_columns(valid_until: Date.yesterday) # rubocop:disable Rails/SkipsModelValidations
    unlock
    post "/q/#{quote.public_token}/approve"

    expect(response).to have_http_status(:unprocessable_entity)
    expect(quote.reload).not_to be_approved
  end

  it 'does not serve a draft' do
    quote.update_columns(status: Quote.statuses[:draft]) # rubocop:disable Rails/SkipsModelValidations
    get "/q/#{quote.public_token}"

    expect(response).to have_http_status(:not_found)
  end
end
