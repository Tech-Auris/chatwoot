require 'rails_helper'

RSpec.describe Sales::Records::AcceptanceProofService do
  let(:version) { create(:terms_version, content: '<h2>Termos</h2><p>Cláusula de fidelidade</p>') }
  let(:quote) do
    create(:sales_quote, prospect_name: 'Ana', company_name: 'Clínica <b>Leger</b>', billing_cycle: :annual, payment_method: :pix,
                         total_amount: 1_000_000)
  end
  let(:acceptance) do
    create(:terms_acceptance, terms_version: version, sales_quote: quote, status: :signed, signer_name: '<script>alert(1)</script>',
                              signer_email: 'ana@leger.com.br', signer_document: '529.982.247-25',
                              signed_at: Time.zone.parse('2026-12-01 13:00:05'), ip_address: '200.1.2.3', user_agent: 'Mozilla <x>')
  end

  before { create(:sales_quote_item, sales_quote: quote, name: 'Plano Pro', quantity: 1) }

  it 'prints the acceptance, the proposal, the full terms text and its hash' do
    html = described_class.new(acceptance).html

    expect(html).to include('ana@leger.com.br', '529.982.247-25', '200.1.2.3', '01/12/2026 10:00:05', 'Plano Pro', 'Anual', 'PIX')
    expect(html).to include(version.content_hash, '03/09/2026', '<p>Cláusula de fidelidade</p>')
    expect(html).to include('Dados do cadastro da proposta')
  end

  it 'escapes what came from the customer' do
    html = described_class.new(acceptance).html

    expect(html).not_to include('<script>alert(1)</script>', 'Mozilla <x>', 'Clínica <b>Leger</b>')
    expect(html).to include('&lt;script&gt;alert(1)&lt;/script&gt;', 'Mozilla &lt;x&gt;')
  end

  it 'refuses a text whose hash does not match the version accepted' do
    version.update_columns(content: '<p>Texto alterado</p>') # rubocop:disable Rails/SkipsModelValidations

    expect { described_class.new(acceptance.reload).html }.to raise_error(described_class::HashMismatch)
  end

  it 'refuses a pending or cancelled acceptance' do
    acceptance.update_columns(status: TermsAcceptance.statuses[:cancelled]) # rubocop:disable Rails/SkipsModelValidations

    expect { described_class.new(acceptance.reload).html }.to raise_error(described_class::NotSigned)
  end

  it 'picks the signed sale acceptance by default' do
    account = create(:account)
    quote.update!(account: account)
    acceptance
    create(:terms_acceptance, account: account, kind: :update, status: :signed, signer_name: 'X', signer_email: 'x@x.com',
                              signed_at: Time.current, ip_address: '1.1.1.1')

    expect(described_class.default_acceptance(Sales::Records::Subject.find(account_id: account.id))).to eq(acceptance)
  end
end
