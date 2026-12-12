require 'rails_helper'

RSpec.describe Billing::OverdueNoticeService do
  let(:auris) { create(:account) }
  let(:billing_inbox) do
    create(:channel_whatsapp, account: auris, provider: 'baileys', sync_templates: false, validate_provider_config: false).inbox
  end
  let(:commercial_inbox) do
    create(:channel_whatsapp, account: auris, provider: 'baileys', sync_templates: false, validate_provider_config: false).inbox
  end
  let(:account) do
    create(:account, name: 'Clínica Bem Viver', locale: 'pt_BR', billing_overdue_since: Time.zone.parse('2026-11-10 14:00 -03:00'),
                     billing_invoice_url: 'https://invoice.stripe.com/i/abc', billing_contact_name: 'Roberto Lima',
                     billing_contact_phone: '(11) 91234-5678', billing_contact_email: 'financeiro@clinica.com.br')
  end
  let(:cycle) { '2026-11-10T17:00:00Z' }
  let(:prospects) { instance_double(Sales::ClickupProspectSearchService, find: { phone: '+55 11 98765-4321' }) }
  let(:emailed) { [] }

  def set_config(name, value)
    InstallationConfig.where(name: name).first_or_create!(value: value.to_s, locked: false).update!(value: value.to_s)
    GlobalConfig.clear_cache
  end

  def notify(kind = 'failed', at: '2026-11-10 15:00 -03:00', cycle: self.cycle)
    travel_to(Time.zone.parse(at)) { described_class.new(account: account.reload, kind: kind, cycle: cycle).perform }
  end

  def whatsapp_messages
    Message.where(inbox: billing_inbox).order(:id)
  end

  def events
    account.billing_events.order(:id).map { |event| [event.event, event.metadata['channel'], event.metadata['recipient']] }
  end

  before do
    create(:sales_quote, account: account, prospect_name: 'Fernanda Alves', prospect_email: 'fernanda@clinica.com.br',
                         prospect_phone: '+5511987654321')
    manager = create(:user, name: 'Dra. Ana', email: 'ana@clinica.com.br')
    create(:account_user, account: account, user: manager, role: :manager)
    set_config('BILLING_WHATSAPP_ACCOUNT_ID', auris.id)
    set_config('BILLING_WHATSAPP_INBOX_ID', billing_inbox.id)
    set_config('COMMERCIAL_WHATSAPP_ACCOUNT_ID', auris.id)
    set_config('COMMERCIAL_WHATSAPP_INBOX_ID', commercial_inbox.id)
    allow(Sales::ClickupProspectSearchService).to receive(:new).and_return(prospects)
    allow(Whatsapp::CanonicalPhoneResolverService).to receive(:new)
      .and_return(instance_double(Whatsapp::CanonicalPhoneResolverService, lookup: nil))
    mailer = instance_double(BillingMailer)
    allow(BillingMailer).to receive(:with).with(account: account).and_return(mailer)
    allow(mailer).to receive(:overdue_notice) do |kind, email, _name|
      emailed << [kind, email]
      instance_double(ActionMailer::MessageDelivery, deliver_now: true)
    end
  end

  def emails(kind = 'failed')
    emailed.select { |sent_kind, _| sent_kind == kind }.map(&:last)
  end

  it 'e-mails the proposal, the customers and the billing contact, and sends one WhatsApp per number from the billing number' do
    notify

    expect(emails).to contain_exactly('fernanda@clinica.com.br', 'ana@clinica.com.br', 'financeiro@clinica.com.br')
    expect(whatsapp_messages.map { |message| message.conversation.contact.phone_number })
      .to eq(%w[+5511987654321 +5511912345678])
    expect(whatsapp_messages.first.content).to include('Olá, Fernanda!', 'Faltam *10 dias*', '(20/11)', 'https://invoice.stripe.com/i/abc')
    expect(Message.where(inbox: commercial_inbox)).to be_empty
    expect(events).to include(['billing_notice_failed_sent', 'email', 'fe***@clinica.com.br'],
                              ['billing_notice_failed_sent', 'whatsapp', '+5511****4321'])
  end

  it 'sends a number or address listed twice only once' do
    account.update!(billing_contact_phone: '+55 11 8765-4321', billing_contact_email: 'FERNANDA@clinica.com.br ')

    notify

    expect(whatsapp_messages.count).to eq(1)
    expect(emails).to contain_exactly('fernanda@clinica.com.br', 'ana@clinica.com.br')
  end

  it 'goes out once per kind and cycle' do
    notify
    expect { notify }.not_to change(account.billing_events, :count)

    expect { notify('reminder', at: '2026-11-15 07:00 -03:00') }.to change(whatsapp_messages, :count).by(2)
    expect(whatsapp_messages.last.content).to include('Faltam *5 dias*')
  end

  it 'sends no billing notice once the account left that cycle' do
    account.update!(billing_overdue_since: nil)

    expect { notify('reminder') }.not_to change(account.billing_events, :count)
  end

  it 'says the payment was received after the account left the ladder' do
    account.update!(billing_overdue_since: nil, billing_invoice_url: nil)

    notify('paid', at: '2026-11-14 10:00 -03:00')

    expect(whatsapp_messages.last.content).to include('Recebemos o pagamento da assinatura da *Clínica Bem Viver* em 14/11')
    expect(events.map(&:first).uniq).to eq(%w[billing_notice_paid_sent])
  end

  it 'records a failed WhatsApp and still sends the e-mail when the billing number is not configured' do
    set_config('BILLING_WHATSAPP_INBOX_ID', '')

    notify

    expect(emails.size).to eq(3)
    expect(Message.count).to eq(0)
    failed = account.billing_events.where(event: 'billing_notice_failed_failed')
    expect(failed.map { |event| event.metadata.values_at('channel', 'error') })
      .to eq([['whatsapp', described_class::NOT_CONFIGURED]] * 2)
  end

  it 'goes on with the other recipients when one WhatsApp fails' do
    messenger = instance_double(Whatsapp::OutboundMessenger, perform: nil)
    allow(Whatsapp::OutboundMessenger).to receive(:new).and_call_original
    allow(Whatsapp::OutboundMessenger).to receive(:new).with(hash_including(phone: '5511987654321')).and_raise(StandardError, 'desconectado')
    allow(Whatsapp::OutboundMessenger).to receive(:new).with(hash_including(phone: '5511912345678')).and_return(messenger)

    notify

    expect(emails.size).to eq(3)
    expect(messenger).to have_received(:perform)
    expect(events).to include(['billing_notice_failed_failed', 'whatsapp', '+5511****4321'],
                              ['billing_notice_failed_sent', 'whatsapp', '+5511****5678'])
  end

  it 'reaches an account without a proposal through its users and billing contact' do
    SalesQuote.where(account: account).delete_all

    notify

    expect(emails).to contain_exactly('ana@clinica.com.br', 'financeiro@clinica.com.br')
    expect(whatsapp_messages.map { |message| message.conversation.contact.phone_number }).to eq(%w[+5511912345678])
    expect(whatsapp_messages.first.content).to start_with('Olá, Roberto!')
  end
end
