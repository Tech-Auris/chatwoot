require 'rails_helper'

RSpec.describe Billing::TokenLadderJob do
  it 'moves every open token invoice and checks the payment method, one failure not stopping the rest' do
    account = create(:account)
    failing = account.token_invoices.create!(stripe_invoice_id: 'in_1', period: '2026-10', due_on: Date.new(2026, 11, 5))
    other = account.token_invoices.create!(stripe_invoice_id: 'in_2', period: '2026-11', due_on: Date.new(2026, 12, 5))
    account.token_invoices.create!(stripe_invoice_id: 'in_3', period: '2026-09', due_on: Date.new(2026, 10, 5), status: :paid)
    advanced = []
    allow(Billing::TokenInvoiceLadder).to receive(:new) do |token_invoice|
      instance_double(Billing::TokenInvoiceLadder).tap do |ladder|
        allow(ladder).to receive(:advance!) do
          raise 'Stripe fora do ar' if token_invoice == failing

          advanced << token_invoice
        end
      end
    end
    requirement = instance_double(Billing::TokenPaymentRequirement, perform: true)
    allow(Billing::TokenPaymentRequirement).to receive(:new).and_return(requirement)

    described_class.perform_now

    expect(advanced).to eq([other])
    expect(requirement).to have_received(:perform)
  end
end
