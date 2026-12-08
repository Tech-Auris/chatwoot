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
end
