require 'rails_helper'

RSpec.describe Billing::RenewalNoticeService do
  let(:auris) { create(:account) }
  let(:billing_inbox) do
    create(:channel_whatsapp, account: auris, provider: 'baileys', sync_templates: false, validate_provider_config: false).inbox
  end
  let(:account) do
    create(:account, name: 'Clínica Bem Viver', locale: 'pt_BR', billing_contact_name: 'Roberto Lima',
                     billing_contact_phone: '(11) 91234-5678', billing_contact_email: 'financeiro@clinica.com.br')
  end
  let(:quote) do
    create(:sales_quote, account: account, billing_cycle: :annual, prospect_name: 'Fernanda Alves',
                         prospect_email: 'fernanda@clinica.com.br', prospect_phone: '+5511987654321')
  end
  let(:renewal) { create(:license_renewal, account: account, sales_quote: quote, due_on: Date.new(2027, 1, 20), amount: 900_000) }
  let(:emailed) { [] }

  def set_config(name, value)
    InstallationConfig.where(name: name).first_or_create!(value: value.to_s, locked: false).update!(value: value.to_s)
    GlobalConfig.clear_cache
  end

  def notify(kind, due_on: renewal.due_on, with_renewal: renewal)
    travel_to(Time.zone.parse('2027-01-05 07:00 -03:00')) do
      described_class.new(account: account.reload, kind: kind, due_on: due_on, renewal: with_renewal).perform
    end
  end

  def whatsapp_messages
    Message.where(inbox: billing_inbox).order(:id)
  end

  before do
    set_config('BILLING_WHATSAPP_ACCOUNT_ID', auris.id)
    set_config('BILLING_WHATSAPP_INBOX_ID', billing_inbox.id)
    allow(Sales::ClickupProspectSearchService).to receive(:new)
      .and_return(instance_double(Sales::ClickupProspectSearchService, find: nil))
    allow(Whatsapp::CanonicalPhoneResolverService).to receive(:new)
      .and_return(instance_double(Whatsapp::CanonicalPhoneResolverService, lookup: nil))
    mailer = instance_double(BillingMailer)
    allow(BillingMailer).to receive(:with).with(account: account).and_return(mailer)
    allow(mailer).to receive(:renewal_notice) do |kind, email, *|
      emailed << [kind, email]
      instance_double(ActionMailer::MessageDelivery, deliver_now: true)
    end
  end

  it 'tells everyone who answers for the account the date, the amount and the renewal link, from the billing number' do
    notify('renewal_15')

    expect(emailed.map(&:last)).to contain_exactly('fernanda@clinica.com.br', 'financeiro@clinica.com.br')
    expect(whatsapp_messages.count).to eq(2)
    expect(whatsapp_messages.first.content).to include('Olá, Fernanda!', '20/01/2027', 'faltam 15 dias', 'R$ 9.000,00',
                                                       'R$ 8.100,00', renewal.public_url, 'Fale com o consultor')
    expect(whatsapp_messages.first.content).not_to include('cancel')
  end

  it 'goes out once per kind and due date' do
    notify('renewal_15')

    expect { notify('renewal_15') }.not_to change(account.billing_events, :count)
    expect { notify('renewal_5') }.to change(whatsapp_messages, :count).by(2)
  end

  it 'only reminds a recurring card that the card will be charged' do
    notify('renewal_card_recurring', with_renewal: nil)

    expect(whatsapp_messages.first.content).to include('cobrança será feita automaticamente no cartão')
    expect(whatsapp_messages.first.content).not_to include('/renovacao/')
  end

  it 'confirms the renewal by e-mail only' do
    notify('renewal_paid')

    expect(emailed.map(&:first).uniq).to eq(['renewal_paid'])
    expect(whatsapp_messages).to be_empty
  end
end
