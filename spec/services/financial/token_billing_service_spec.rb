require 'rails_helper'

RSpec.describe Financial::TokenBillingService do
  subject(:service) { described_class.new(prices: prices, period: '2026-07', client: client) }

  let(:client) { instance_double(Integrations::Stripe::Client) }
  # The unit prices of the invoice the team issues by hand today.
  let(:catalog) do
    [
      stripe_price('price_text', 6, 'Mensagens de Texto'),
      stripe_price('price_media', 10, 'Respostas a imagens, arquivos e transcrições de áudio'),
      stripe_price('price_audio', 49, 'Mensagens de Áudio')
    ]
  end
  let(:prices) { { text: 'price_text', media: 'price_media', audio: 'price_audio' } }
  let(:account) { create(:account, name: 'Cardionorte', stripe_customer_id: 'cus_1') }

  def stripe_price(id, unit_amount, nickname)
    Struct.new(:id, :unit_amount, :currency, :nickname).new(id, unit_amount, 'brl', nickname)
  end

  def stripe_invoice(status: 'open', period: '2026-07', source: 'token_batch')
    Struct.new(:id, :number, :status, :metadata)
          .new('in_old', 'A-000', status, { 'aurischat_billing_source' => source, 'aurischat_billing_period' => period })
  end

  def stub_invoices(*invoices)
    allow(client).to receive(:list_invoices).with(customer_id: 'cus_1', limit: 100).and_return(Struct.new(:data).new(invoices))
  end

  before do
    allow(client).to receive(:list_prices).and_return(Struct.new(:data).new(catalog))
    allow(client).to receive(:list_invoices).and_return(Struct.new(:data).new([]))
    allow(client).to receive(:saved_card).and_return(nil)
  end

  describe '#preview' do
    # Reproduces the July invoice: 1.480 × R$0,06 + 129 × R$0,10 + 3 × R$0,49.
    it 'computes the same total the team bills by hand' do
      result = service.preview([{ account_id: account.id, text: 1480, media: 129, audio: 3 }])

      line = result[:lines].first
      expect(line[:total_amount]).to eq(10_317)
      expect(result[:total_amount]).to eq(10_317)
      expect(line[:items].map { |item| item[:amount] }).to eq([8880, 1290, 147])
    end

    it 'adds up every billable customer into the batch total' do
      other = create(:account, stripe_customer_id: 'cus_2')

      result = service.preview(
        [{ account_id: account.id, text: 100, media: 0, audio: 0 },
         { account_id: other.id, text: 0, media: 10, audio: 2 }]
      )

      expect(result[:total_amount]).to eq(600 + 100 + 98)
      expect(result[:billable_count]).to eq(2)
    end

    it 'leaves out the categories with no usage' do
      result = service.preview([{ account_id: account.id, text: 50, media: 0, audio: 0 }])

      expect(result[:lines].first[:items].map { |item| item[:category] }).to eq([:text])
    end

    # These three cases are why the preview exists: they have to be visible
    # before anything is issued, not discovered as a failure afterwards.
    it 'flags an account that nobody reconciled with Stripe' do
      unlinked = create(:account, name: 'Sem Vínculo')

      line = service.preview([{ account_id: unlinked.id, text: 10, media: 0, audio: 0 }])[:lines].first

      expect(line).to include(billable: false, issue: 'conta sem cliente do Stripe vinculado')
    end

    it 'flags an account id that does not exist here' do
      line = service.preview([{ account_id: 999_999, account_name: 'Fantasma', text: 10, media: 0, audio: 0 }])[:lines].first

      expect(line).to include(billable: false, issue: 'conta não encontrada', account_name: 'Fantasma')
    end

    # Internal accounts, courtesy and contracts where usage is bundled: the batch
    # has to leave those out on its own, not depend on someone editing the
    # spreadsheet every month.
    it 'flags an account that is not charged for tokens' do
      account.update!(token_billing_enabled: false)

      line = service.preview([{ account_id: account.id, text: 1480, media: 129, audio: 3 }])[:lines].first

      expect(line).to include(billable: false, issue: 'cobrança de tokens desativada para esta conta')
    end

    it 'bills every account by default' do
      line = service.preview([{ account_id: account.id, text: 10, media: 0, audio: 0 }])[:lines].first

      expect(account.token_billing_enabled).to be true
      expect(line[:billable]).to be true
    end

    it 'flags a customer with nothing to charge instead of issuing an empty invoice' do
      line = service.preview([{ account_id: account.id, text: 0, media: 0, audio: 0 }])[:lines].first

      expect(line).to include(billable: false, issue: 'consumo zerado')
    end

    it 'refuses to price anything when a category has no price chosen' do
      service = described_class.new(prices: { text: 'price_text', media: '', audio: 'price_audio' }, period: '2026-07', client: client)

      expect { service.preview([{ account_id: account.id, text: 1, media: 0, audio: 0 }]) }
        .to raise_error(described_class::MissingPrices, /Escolha o preço/)
    end

    it 'refuses a price that is no longer in the catalog' do
      service = described_class.new(prices: prices.merge(audio: 'price_apagado'), period: '2026-07', client: client)

      expect { service.preview([{ account_id: account.id, text: 1, media: 0, audio: 0 }]) }
        .to raise_error(described_class::MissingPrices, /price_apagado/)
    end
  end

  describe 'period lock' do
    let(:row) { { account_id: account.id, text: 10, media: 0, audio: 0 } }

    it 'refuses to price a batch without a period' do
      service = described_class.new(prices: prices, period: ' ', client: client)

      expect { service.preview([row]) }.to raise_error(described_class::MissingPeriod, /Informe o período/)
    end

    it 'leaves out a customer that already has a token invoice for the period' do
      stub_invoices(stripe_invoice(status: 'paid'))

      line = service.preview([row])[:lines].first

      expect(line).to include(billable: false, issue: 'já faturado neste período (fatura A-000)')
    end

    it 'bills again a period whose invoice was voided' do
      stub_invoices(stripe_invoice(status: 'void'))

      expect(service.preview([row])[:lines].first[:billable]).to be true
    end

    it 'does not count an invoice from another period or another source' do
      stub_invoices(stripe_invoice(period: '2026-06'), stripe_invoice(source: 'manual'))

      expect(service.preview([row])[:lines].first[:billable]).to be true
    end

    it 'bills a customer repeated in the spreadsheet only once' do
      lines = service.preview([row, row])[:lines]

      expect(lines.map { |line| line[:billable] }).to eq([true, false])
      expect(lines.last[:issue]).to eq('cliente repetido na planilha')
    end

    it 'does not issue an invoice for a customer already billed in the period' do
      stub_invoices(stripe_invoice)
      expect(client).not_to receive(:create_invoice)

      expect(service.perform([row]).first).to include(status: 'skipped', error: 'já faturado neste período (fatura A-000)')
    end
  end

  describe '#perform' do
    let(:invoice_struct) { Struct.new(:id, :number, :hosted_invoice_url, :status, :total) }
    let(:invoice) { invoice_struct.new('in_1', 'A-001', 'https://invoice.stripe.com/x', 'open', 10_317) }

    # Issued on day 1, due on day 5 (Brazil time).
    around { |example| travel_to(Time.zone.parse('2026-08-01 12:00 -03:00')) { example.run } }

    it 'issues one invoice per customer with a line per category' do
      expect(client).to receive(:create_invoice).with(
        customer_id: 'cus_1',
        items: [{ price_id: 'price_text', quantity: 1480 }, { price_id: 'price_media', quantity: 129 },
                { price_id: 'price_audio', quantity: 3 }],
        days_until_due: 4,
        description: 'Cobrança Tokens - Julho/2026',
        metadata: { 'aurischat_billing_source' => 'token_batch', 'aurischat_billing_period' => '2026-07' },
        payment_method_id: nil,
        send_email: true
      ).and_return(invoice)

      results = service.perform(
        [{ account_id: account.id, text: 1480, media: 129, audio: 3 }],
        description: 'Cobrança Tokens - Julho/2026'
      )

      expect(results.first).to include(status: 'issued', invoice_number: 'A-001', total_amount: 10_317)
    end

    it 'keeps the invoice with its usage report and announces it to the customer' do
      allow(client).to receive(:create_invoice).and_return(invoice)

      expect { service.perform([{ account_id: account.id, text: 1480, media: 129, audio: 3 }]) }
        .to have_enqueued_job(Billing::TokenNoticeJob).with(account.id, 'token_issued', anything, anything)

      token_invoice = account.token_invoices.last
      expect(token_invoice).to have_attributes(stripe_invoice_id: 'in_1', period: '2026-07', amount: 10_317,
                                               due_on: Date.new(2026, 8, 5), status: 'open')
      expect(token_invoice.items).to eq([{ 'category' => 'text', 'quantity' => 1480, 'amount' => 8880 },
                                         { 'category' => 'media', 'quantity' => 129, 'amount' => 1290 },
                                         { 'category' => 'audio', 'quantity' => 3, 'amount' => 147 }])
      expect(account.billing_events.pluck(:event)).to eq(['token_invoice_issued'])
    end

    it 'is due 4 days after an issue past day 4' do
      travel_back
      travel_to(Time.zone.parse('2026-08-06 12:00 -03:00'))
      expect(client).to receive(:create_invoice).with(hash_including(days_until_due: 4)).and_return(invoice)

      service.perform([{ account_id: account.id, text: 10, media: 0, audio: 0 }])

      expect(account.token_invoices.last.due_on).to eq(Date.new(2026, 8, 10))
    end

    it 'does not mail Stripe\'s invoice to a customer charged on the card on the due date' do
      account.update!(token_payment_method: :card, token_payment_method_id: 'pm_1')
      expect(client).to receive(:create_invoice).with(hash_including(send_email: false)).and_return(invoice)

      service.perform([{ account_id: account.id, text: 10, media: 0, audio: 0 }])
    end

    context 'when the account pays by boleto' do
      let(:asaas) { instance_double(Integrations::Asaas::Client) }

      before do
        account.update!(token_payment_method: :boleto)
        create(:sales_quote, account: account, asaas_customer_id: 'cus_asaas')
        allow(Integrations::Asaas::Client).to receive(:new).and_return(asaas)
        allow(client).to receive(:create_invoice).and_return(invoice)
      end

      it 'opens the boleto in Asaas tied to the Stripe invoice' do
        expect(asaas).to receive(:create_payment).with(
          customer_id: 'cus_asaas', billing_type: 'BOLETO', value_cents: 10_317, due_date: Date.new(2026, 8, 5),
          description: 'Tokens da IA Auris · 2026-07', external_reference: 'in_1'
        ).and_return('id' => 'pay_1', 'bankSlipUrl' => 'https://asaas.com/b/pay_1')

        result = service.perform([{ account_id: account.id, text: 1480, media: 129, audio: 3 }]).first

        expect(account.token_invoices.last).to have_attributes(asaas_payment_id: 'pay_1', boleto_url: 'https://asaas.com/b/pay_1')
        expect(result[:boleto_url]).to eq('https://asaas.com/b/pay_1')
      end

      it 'keeps the invoice when the boleto cannot be opened' do
        allow(asaas).to receive(:create_payment).and_raise(Integrations::Asaas::Client::Error, 'Asaas fora do ar')

        result = service.perform([{ account_id: account.id, text: 10, media: 0, audio: 0 }]).first

        expect(result[:status]).to eq('issued')
        expect(account.billing_events.pluck(:event)).to include('token_boleto_failed')
      end
    end

    context 'when the customer has a saved card' do
      let(:row) { { account_id: account.id, text: 10, media: 0, audio: 0 } }
      let(:paid) { invoice_struct.new('in_1', 'A-001', 'https://invoice.stripe.com/x', 'paid', 60) }

      before do
        card = Struct.new(:id, :card).new('pm_1', Struct.new(:brand, :last4).new('visa', '4242'))
        allow(client).to receive(:saved_card).with('cus_1').and_return(card)
      end

      it 'shows the card on the reconciliation' do
        expect(service.preview([row])[:lines].first[:card]).to eq(id: 'pm_1', brand: 'visa', last4: '4242')
      end

      it 'charges the card instead of e-mailing the invoice' do
        expect(client).to receive(:create_invoice)
          .with(hash_including(payment_method_id: 'pm_1', send_email: false)).and_return(paid)

        expect(service.perform([row], charge_cards: true).first).to include(status: 'charged', invoice_number: 'A-001')
      end

      # The invoice stays open and nobody was mailed, so the team has to act.
      it 'reports a declined card so the team sends the link by hand' do
        allow(client).to receive(:create_invoice).and_return(paid.dup.tap { |invoice| invoice.status = 'open' })

        expect(service.perform([row], charge_cards: true).first).to include(status: 'charge_failed', invoice_url: 'https://invoice.stripe.com/x')
      end

      it 'e-mails the invoice when charging cards was not asked for' do
        expect(client).to receive(:create_invoice)
          .with(hash_including(payment_method_id: nil, send_email: true)).and_return(invoice)

        expect(service.perform([row]).first).to include(status: 'issued')
      end
    end

    it 'skips the rows the preview had already flagged' do
      unlinked = create(:account)

      results = service.perform([{ account_id: unlinked.id, text: 10, media: 0, audio: 0 }])

      expect(results.first).to include(status: 'skipped', error: 'conta sem cliente do Stripe vinculado')
    end

    # One customer refused by Stripe must not cost the whole batch: the rest
    # still goes out and the report names who failed.
    it 'carries on when Stripe refuses one of the customers' do
      other = create(:account, name: 'Segunda', stripe_customer_id: 'cus_2')
      allow(client).to receive(:create_invoice).with(hash_including(customer_id: 'cus_1'))
                                               .and_raise(Integrations::Stripe::Client::InvalidRequest, 'No such customer')
      allow(client).to receive(:create_invoice).with(hash_including(customer_id: 'cus_2')).and_return(invoice)

      results = service.perform(
        [{ account_id: account.id, text: 10, media: 0, audio: 0 },
         { account_id: other.id, text: 20, media: 0, audio: 0 }]
      )

      expect(results.map { |row| row[:status] }).to eq(%w[failed issued])
      expect(results.first[:error]).to eq('No such customer')
    end
  end
end
