require 'rails_helper'

RSpec.describe Billing::TokenNoticeService do
  let(:auris) { create(:account) }
  let(:billing_inbox) do
    create(:channel_whatsapp, account: auris, provider: 'baileys', sync_templates: false, validate_provider_config: false).inbox
  end
  let(:account) do
    create(:account, name: 'Clínica Sorriso Vivo', locale: 'pt_BR', billing_contact_name: 'Roberto Lima',
                     billing_contact_phone: '(11) 91234-5678', billing_contact_email: 'financeiro@clinica.com.br')
  end
  let(:token_invoice) do
    account.token_invoices.create!(stripe_invoice_id: 'in_1', period: '2026-11', amount: 81_240, due_on: Date.new(2026, 12, 5),
                                   hosted_invoice_url: 'https://invoice.stripe.com/in_1',
                                   items: [{ category: 'text', quantity: 9820, amount: 58_920 },
                                           { category: 'audio', quantity: 372, amount: 7440 }])
  end
  let(:emailed) { [] }

  def set_config(name, value)
    InstallationConfig.where(name: name).first_or_create!(value: value.to_s, locked: false).update!(value: value.to_s)
    GlobalConfig.clear_cache
  end

  def notify(kind, at: '2026-12-06 07:00 -03:00', cycle: described_class.invoice_cycle(token_invoice))
    travel_to(Time.zone.parse(at)) do
      described_class.new(account: account.reload, kind: kind, cycle: cycle, token_invoice: token_invoice).perform
    end
  end

  def whatsapp_texts
    Message.where(inbox: billing_inbox).order(:id).pluck(:content)
  end

  before do
    set_config('BILLING_WHATSAPP_ACCOUNT_ID', auris.id)
    set_config('BILLING_WHATSAPP_INBOX_ID', billing_inbox.id)
    allow(Whatsapp::CanonicalPhoneResolverService).to receive(:new)
      .and_return(instance_double(Whatsapp::CanonicalPhoneResolverService, lookup: nil))
    mailer = instance_double(BillingMailer)
    allow(BillingMailer).to receive(:with).with(account: account).and_return(mailer)
    allow(mailer).to receive(:overdue_notice) do |kind, email, _name, token_invoice_id|
      emailed << [kind, email, token_invoice_id]
      instance_double(ActionMailer::MessageDelivery, deliver_now: true)
    end
  end

  it 'warns on day 6 by e-mail and WhatsApp, with the deadline and the payment link' do
    notify('token_overdue')

    expect(emailed).to include(['token_overdue', 'financeiro@clinica.com.br', token_invoice.id])
    text = whatsapp_texts.last
    expect(text).to include('Olá, Roberto! Aqui é do financeiro da Auris.')
    expect(text).to include('Não identificamos o pagamento da fatura de tokens da IA da *Clínica Sorriso Vivo* ' \
                            '(novembro/2026, R$ 812,40, vencida em 05/12).')
    expect(text).to include('pague até *10/12*. Sem o pagamento, a IA será desligada em *11/12*. A plataforma continua funcionando normalmente.')
    expect(text).to include('Para pagar: https://invoice.stripe.com/in_1')
  end

  it 'sends the invoice on day 1 with the usage report and, for a card, the charge date' do
    account.update!(token_payment_method: :card)

    notify('token_issued', at: '2026-12-01 09:00 -03:00')

    expect(whatsapp_texts.last).to include('Consumo: 9.820 mensagens de texto (R$ 589,20), 372 áudios (R$ 74,40).')
    expect(whatsapp_texts.last).to include('automaticamente no cartão cadastrado no dia 05/12')
  end

  it 'points a boleto customer to the boleto' do
    account.update!(token_payment_method: :boleto)
    token_invoice.update!(boleto_url: 'https://asaas.com/b/pay_1')

    notify('token_issued', at: '2026-12-01 09:00 -03:00')

    expect(whatsapp_texts.last).to include('Para pagar: https://asaas.com/b/pay_1')
  end

  it 'sends each notice once' do
    notify('token_overdue')
    notify('token_overdue')

    expect(whatsapp_texts.size).to eq(1)
    expect(account.billing_events.pluck(:event).uniq).to eq(['billing_notice_token_overdue_sent'])
  end

  it 'drops a warning about an invoice paid in the meantime' do
    token_invoice.update!(status: :paid)

    notify('token_overdue')

    expect(whatsapp_texts).to be_empty
    expect(emailed).to be_empty
  end

  it 'asks for the payment method with the deadline' do
    since = Time.zone.parse('2026-12-01 07:00 -03:00')
    account.update!(token_payment_missing_since: since)

    travel_to(since) { described_class.new(account: account, kind: 'token_payment_missing', cycle: since.iso8601).perform }

    expect(whatsapp_texts.last).to include('Cadastre até *05/12* em Configurações → Minha assinatura. ' \
                                           'Sem o cadastro, a IA será desligada em *06/12*.')
    expect(whatsapp_texts.last).to include("/app/accounts/#{account.id}/settings/subscription")
  end
end
