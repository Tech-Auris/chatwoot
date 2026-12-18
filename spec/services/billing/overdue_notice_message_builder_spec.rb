require 'rails_helper'

RSpec.describe Billing::OverdueNoticeMessageBuilder do
  let(:account) do
    create(:account, name: 'Clínica <Bem> Viver', billing_overdue_since: Time.zone.parse('2026-11-10 16:00 -03:00'),
                     billing_invoice_url: 'https://invoice.stripe.com/i/abc')
  end

  def builder(kind, at:)
    travel_to(Time.zone.parse(at)) do
      built = described_class.new(account: account, kind: kind)
      yield built
    end
  end

  around { |example| I18n.with_locale(:pt_BR) { example.run } }

  it 'tells on day 0 that the AI was turned off, the days left with the date, the link and that it comes back alone' do
    builder('failed', at: '2026-11-10 16:05 -03:00') do |notice|
      text = notice.whatsapp('Fernanda Alves')

      expect(text).to start_with('Olá, Fernanda! Aqui é do financeiro da Auris.')
      expect(text).to include('não foi aprovado hoje (10/11)', '*IA foi desligada*', 'acompanhar o chat manualmente',
                              'Faltam *10 dias* para a suspensão do acesso (20/11)', 'Para regularizar: https://invoice.stripe.com/i/abc',
                              'voltam ao normal automaticamente')
      expect(notice.subject).to eq('Pagamento não aprovado: a IA da Clínica <Bem> Viver foi desligada')
    end
  end

  it 'counts the days left on the reminder' do
    builder('reminder', at: '2026-11-15 07:00 -03:00') do |notice|
      expect(notice.whatsapp(nil)).to start_with('Olá! Aqui é')
      expect(notice.whatsapp(nil)).to include('não foi aprovado em 10/11', 'Faltam *5 dias*', '(20/11)')
      expect(notice.subject).to eq('Pagamento pendente: faltam 5 dias para a suspensão')
    end
  end

  it 'says the access is suspended tomorrow on the last day' do
    builder('last_day', at: '2026-11-19 07:00 -03:00') do |notice|
      expect(notice.whatsapp('Ana')).to include('será *suspenso amanhã* (20/11)')
    end
  end

  it 'says the access was suspended and how to pay' do
    builder('suspended', at: '2026-11-20 07:00 -03:00') do |notice|
      expect(notice.whatsapp('Ana')).to include('*acesso à plataforma foi suspenso* hoje (20/11)', 'Para regularizar: https://invoice.stripe.com/i/abc')
    end
  end

  it 'says the payment was received, without a payment link' do
    account.update!(billing_overdue_since: nil, billing_invoice_url: nil)

    builder('paid', at: '2026-11-14 10:00 -03:00') do |notice|
      expect(notice.whatsapp('Roberto Lima')).to eq(
        "Olá, Roberto! Aqui é do financeiro da Auris.\n\n" \
        "Recebemos o pagamento da assinatura da *Clínica <Bem> Viver* em 14/11.\n\n" \
        "A *IA já voltou a responder* os pacientes e o acesso à plataforma está normal. Não é preciso fazer mais nada.\n\n" \
        'Obrigado!'
      )
      expect(notice).not_to be_paid_link
    end
  end

  context 'with an older monthly customer' do
    let(:event) { { amount: 59_900, collection_method: 'send_invoice' } }

    before do
      account.update!(billing_ladder_track: 'legacy_monthly')
      account.billing_events.create!(event: 'payment_failed', metadata: event, created_at: account.billing_overdue_since)
    end

    it 'warns with the AI still on, the amount, the dates and the link to register a card' do
      builder('warning', at: '2026-11-10 16:05 -03:00') do |notice|
        expect(notice.whatsapp('Ana')).to include('(R$ 599,00)', '*IA será desligada em 3 dias* (13/11)', 'a IA continua respondendo',
                                                  'suspenso em 20/11', 'Para regularizar: https://invoice.stripe.com/i/abc',
                                                  'cartão é a forma de pagamento padrão', '/cartao-assinatura/')
        expect(notice.subject).to include('será desligada em 13/11')
        expect(notice.email_paragraphs('Ana').join).to match(%r{<a href="http[^"]+/cartao-assinatura/[^"]+">cadastrar cartão</a>})
      end
    end

    it 'says on day 3 that the AI was turned off' do
      builder('ai_disabled', at: '2026-11-13 07:00 -03:00') do |notice|
        expect(notice.whatsapp('Ana')).to include('*IA foi desligada* hoje', 'Faltam *7 dias*', '/cartao-assinatura/')
      end
    end

    it 'does not offer the card to who already pays by card' do
      event[:collection_method] = 'charge_automatically'
      account.billing_events.delete_all
      account.billing_events.create!(event: 'payment_failed', metadata: event)

      builder('warning', at: '2026-11-10 16:05 -03:00') do |notice|
        expect(notice.whatsapp('Ana')).not_to include('cartao-assinatura')
      end
    end
  end

  it 'escapes the clinic name in the e-mail and puts the bold parts in tags' do
    builder('reminder', at: '2026-11-15 07:00 -03:00') do |notice|
      paragraphs = notice.email_paragraphs('Dra. Fernanda')

      expect(paragraphs.first).to eq('Olá, Dra. Fernanda,')
      expect(paragraphs.second).to include('<strong>Clínica &lt;Bem&gt; Viver</strong>')
      expect(paragraphs.third).to include('<strong>5 dias</strong>')
    end
  end
end
