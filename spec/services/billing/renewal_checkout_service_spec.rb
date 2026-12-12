require 'rails_helper'

RSpec.describe Billing::RenewalCheckoutService do
  let(:account) { create(:account, stripe_customer_id: 'cus_1') }
  let(:quote) do
    create(:sales_quote, account: account, billing_cycle: :annual, prospect_document: '52998224725', prospect_email: 'dono@clinica.com',
                         asaas_customer_id: 'cus_asaas_1')
  end
  let(:renewal) do
    create(:license_renewal, account: account, sales_quote: quote, amount: 900_000, terms_accepted_at: Time.current, due_on: Date.new(2027, 3, 1))
  end
  let(:inter) { instance_double(Integrations::Inter::Client, configured?: true) }
  let(:asaas) { instance_double(Integrations::Asaas::Client) }

  before do
    create(:sales_contract, sales_quote: quote, status: :signed, signed_at: 1.year.ago)
    allow(Integrations::Inter::Client).to receive(:new).and_return(inter)
    allow(Integrations::Asaas::Client).to receive(:new).and_return(asaas)
    InstallationConfig.where(name: 'INTER_PIX_KEY').first_or_create!(value: 'pix@auris.com.br')
    GlobalConfig.clear_cache
  end

  def checkout(method)
    described_class.new(renewal: renewal, payment_method: method).perform
  end

  it 'opens a PIX cob at the discounted price and freezes the amount' do
    expect(inter).to receive(:create_cob).with(hash_including(value_cents: 810_000))
                                         .and_return('txid' => 'aurisren1', 'pixCopiaECola' => '000201pix')

    expect(checkout('pix')).to be_nil
    expect(renewal.reload).to have_attributes(payment_method: 'pix', amount: 900_000, inter_txid: 'aurisren1', inter_pix_payload: '000201pix')
  end

  it 'opens the card in 12 interest-free parcels on AsaaS' do
    expect(asaas).to receive(:create_installment).with(hash_including(customer_id: 'cus_asaas_1', billing_type: 'CREDIT_CARD',
                                                                      total_value_cents: 900_000, installment_count: 12))
                                                 .and_return('id' => 'inst_1')
    allow(asaas).to receive(:list_installment_payments).and_return([{ 'dueDate' => '2027-01-01', 'invoiceUrl' => 'https://asaas.com/i/1' }])

    expect(checkout('card')).to eq('https://asaas.com/i/1')
    expect(renewal.reload).to have_attributes(payment_method: 'card', asaas_installment_id: 'inst_1')
  end

  it 'refuses the boleto until the consultant releases it' do
    expect { checkout('boleto') }.to raise_error(described_class::Error, /indisponível/)
  end

  it 'refuses to open a payment before the terms are accepted' do
    renewal.update!(terms_accepted_at: nil)

    expect { checkout('pix') }.to raise_error(described_class::Error, /contrato/)
  end
end
