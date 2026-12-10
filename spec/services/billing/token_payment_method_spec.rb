require 'rails_helper'

RSpec.describe Billing::TokenPaymentMethod do
  let(:account) { create(:account, stripe_customer_id: 'cus_1') }
  let(:stripe) { instance_double(Integrations::Stripe::Client) }

  before do
    allow(Integrations::Stripe::Client).to receive(:new).and_return(stripe)
    allow(stripe).to receive(:retrieve_setup_intent).with('seti_1')
                                                    .and_return(Stripe::SetupIntent.construct_from(payment_method: 'pm_1', customer: 'cus_1'))
    allow(stripe).to receive(:set_default_payment_method)
  end

  it 'saves the card of a setup session as the default card of the customer' do
    described_class.new(account).save_card!('seti_1')

    expect(account.reload).to have_attributes(token_payment_method: 'card', token_payment_method_id: 'pm_1')
    expect(stripe).to have_received(:set_default_payment_method).with('cus_1', 'pm_1')
    expect(account.billing_events.pluck(:event)).to eq(['token_card_saved'])
  end

  it 'gives the AI back when the missing payment method is registered' do
    account.update!(token_payment_missing_since: 6.days.ago)
    Billing::DelinquencyLadder.new(account).hold!(:token_payment_missing)

    described_class.new(account.reload).save_card!('seti_1')

    expect(account.reload).to have_attributes(status: 'active', token_payment_missing_since: nil, billing_ai_hold_reasons: [])
  end

  it 'turns the boleto on and off, back to the card when there is one' do
    account.update!(token_payment_method: :card, token_payment_method_id: 'pm_1')
    service = described_class.new(account)

    service.allow_boleto!(true)
    expect(account.reload).to be_token_payment_method_boleto

    service.allow_boleto!(false)
    expect(account.reload).to be_token_payment_method_card
  end

  describe '#adopt_from_quote! (sale and backfill)' do
    it 'takes the card of the proposal Tokens step' do
      quote = create(:sales_quote, account: account, token_payment_method_id: 'seti_1')

      expect(described_class.new(account).adopt_from_quote!(quote)).to eq('card')
      expect(account.reload.token_payment_method_id).to eq('pm_1')
    end

    it 'takes the card waived by the seller as boleto' do
      quote = create(:sales_quote, account: account, token_card_waived_at: Time.current)

      expect(described_class.new(account).adopt_from_quote!(quote)).to eq('boleto')
      expect(account.reload).to be_token_payment_method_boleto
    end

    it 'leaves an account that already has a payment method' do
      account.update!(token_payment_method: :boleto)
      quote = create(:sales_quote, account: account, token_payment_method_id: 'seti_1')

      expect(described_class.new(account).adopt_from_quote!(quote)).to be_nil
      expect(account.reload).to be_token_payment_method_boleto
    end
  end
end
