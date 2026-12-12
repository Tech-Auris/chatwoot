require 'rails_helper'

RSpec.describe Billing::RenewalContractService do
  let(:account) { create(:account) }
  let(:renewal) { create(:license_renewal, account: account, sales_quote: nil, due_on: Date.new(2027, 3, 1), amount: 900_000) }
  let(:client) { instance_double(Integrations::Autentique::Client) }
  let(:form) do
    Sales::ContractForm.new(person_type: 'pj', razao_social: 'Clínica Cinco Ltda', cnpj: '11.222.333/0001-81', nome: 'Maria Souza',
                            cpf: '529.982.247-25', email: 'maria@clinica.com.br', whatsapp: '61981402211', cep: '70000000',
                            logradouro: 'Rua A', numero: '1', bairro: 'Centro', cidade: 'Brasília', uf: 'DF', payment_method: 'pix')
  end
  let(:rendered) { [] }

  before do
    create(:account_subscription, account: account, billing_cycle: 'annual')
    allow(Sales::ContractPdfService).to receive(:new) do |html|
      rendered << html
      instance_double(Sales::ContractPdfService, to_pdf: '%PDF')
    end
    allow(client).to receive(:me).and_return('email' => 'auris@auris.com.br')
    signatures = [{ 'email' => 'maria@clinica.com.br', 'link' => { 'short_link' => 'https://assina.ae/m' } }]
    allow(client).to receive(:create_document).and_return({ 'id' => 'doc-r1', 'signatures' => signatures },
                                                          { 'id' => 'doc-r2', 'signatures' => signatures })
    allow(client).to receive(:sign_document).and_return(true)
    allow(client).to receive(:delete_document).and_return(true)
    SalesContractTemplate.current.update!(content: '<p>{{periodo_licenca}} · {{forma_pagamento}}</p>')
  end

  def perform
    described_class.new(renewal: renewal, form: form, client: client).perform
  end

  it 'sends the contract in force for the new period, with Auris signing first, tied to the account and the renewal' do
    contract = perform

    expect(contract).to have_attributes(account: account, license_renewal: renewal, sales_quote: nil, status: 'awaiting_signature',
                                        signing_url: 'https://assina.ae/m', payment_method: 'pix')
    expect(renewal.reload.sales_contract).to eq(contract)
    expect(client).to have_received(:create_document).with(hash_including(signers: [{ email: 'auris@auris.com.br', action: 'SIGN' },
                                                                                    { email: 'maria@clinica.com.br', action: 'SIGN' }]))
    expect(rendered.first).to include('de 01/03/2027 a 29/02/2028', 'R$ 8.100,00', '10% de desconto')
  end

  it 'replaces the contract waiting for the signature when the data changes' do
    first = perform

    perform

    expect(first.reload.status).to eq('cancelled')
    expect(client).to have_received(:delete_document).with('doc-r1')
  end

  it 'refuses the boleto before the consultant releases it' do
    form.payment_method = 'boleto'

    expect { perform }.to raise_error(described_class::Error, /não disponível/)
  end
end
