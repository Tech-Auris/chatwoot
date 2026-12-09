require 'rails_helper'

RSpec.describe BillingMailer do
  let(:account) { create(:account, locale: 'pt_BR') }
  let(:adjustment) do
    travel_to(Time.zone.parse('2026-12-07 12:00 -03:00')) do
      PriceAdjustment.create!(stripe_product_id: 'prod_plan', old_unit_amount: 50_000, new_unit_amount: 55_000,
                              effective_on: Date.new(2027, 2, 1))
    end
  end
  let(:item) do
    adjustment.items.create!(account: account, stripe_subscription_id: 'sub_1', stripe_subscription_item_id: 'si_plan',
                             old_amount: 45_000, new_amount: 49_500, first_invoice_on: Date.new(2027, 2, 5))
  end

  around { |example| with_modified_env(SMTP_ADDRESS: 'smtp.example.com') { example.run } }

  describe '#price_adjustment' do
    let(:mail) { described_class.with(account: account).price_adjustment(item, ['contato@clinica.com.br', 'dono@clinica.com.br']) }

    it 'tells the customer their own final amounts and the month of the first new invoice' do
      expect(mail.to).to eq(['contato@clinica.com.br', 'dono@clinica.com.br'])
      expect(mail.subject).to eq('Atualização no valor do seu plano Auris')
      expect(mail.body.encoded).to include('A partir da cobrança de fevereiro de 2027')
      expect(mail.body.encoded).to include('R$ 450,00')
      expect(mail.body.encoded).to include('R$ 495,00')
      expect(mail.body.encoded).to include("accounts/#{account.id}/settings/subscription")
    end
  end

  describe '#overdue_notice' do
    let(:account) do
      create(:account, name: 'Clínica Bem Viver', locale: 'pt_BR', billing_overdue_since: Time.zone.parse('2026-11-10 14:00 -03:00'),
                       billing_invoice_url: 'https://invoice.stripe.com/i/abc')
    end

    it 'sends one billing notice with the "Regularizar pagamento" button' do
      mail = travel_to(Time.zone.parse('2026-11-15 07:00 -03:00')) do
        described_class.with(account: account).overdue_notice('reminder', 'fernanda@clinica.com.br', 'Fernanda Alves').message
      end

      expect(mail.to).to eq(['fernanda@clinica.com.br'])
      expect(mail.subject).to eq('Pagamento pendente: faltam 5 dias para a suspensão')
      expect(mail.body.encoded).to include('Olá, Fernanda,', '<strong>Clínica Bem Viver</strong>', '<strong>5 dias</strong>',
                                           'href="https://invoice.stripe.com/i/abc"', 'Regularizar pagamento')
    end

    it 'says the payment was received, without the button' do
      account.update!(billing_overdue_since: nil, billing_invoice_url: nil)

      mail = described_class.with(account: account).overdue_notice('paid', 'fernanda@clinica.com.br', nil).message

      expect(mail.subject).to eq('Pagamento recebido: tudo normalizado')
      expect(mail.body.encoded).to include('<strong>IA já voltou a responder</strong>')
      expect(mail.body.encoded).not_to include('Regularizar pagamento')
    end
  end
end
