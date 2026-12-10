require 'rails_helper'

RSpec.describe Billing::TokenPaymentRequirement do
  let!(:account) { create(:account) }

  def require_payment_method(value)
    InstallationConfig.where(name: described_class::CONFIG_KEY).first_or_create!(value: value, locked: false).update!(value: value)
    GlobalConfig.clear_cache
  end

  def run_on(day)
    travel_to(Time.zone.parse("2026-12-#{day} 07:00 -03:00")) { described_class.new.perform }
  end

  context 'with the key off' do
    before { require_payment_method(false) }

    it 'leaves every account alone' do
      expect { run_on('01') }.not_to have_enqueued_job(Billing::TokenNoticeJob)
      expect(account.reload.token_payment_missing_since).to be_nil
    end

    it 'lets go of the accounts it held when the key was on' do
      account.update!(token_payment_missing_since: 1.week.ago)
      Billing::DelinquencyLadder.new(account).hold!(:token_payment_missing)

      run_on('10')

      expect(account.reload).to have_attributes(status: 'active', token_payment_missing_since: nil)
    end
  end

  context 'with the key on' do
    before { require_payment_method(true) }

    it 'warns an account with the AI on and no payment method, then turns the AI off after 5 days' do
      expect { run_on('01') }.to have_enqueued_job(Billing::TokenNoticeJob).with(account.id, 'token_payment_missing', anything)
      run_on('05')
      expect(account.reload).to be_active

      expect { run_on('06') }.to have_enqueued_job(Billing::TokenNoticeJob)
        .with(account.id, 'token_payment_missing_ai_disabled', anything)
      expect(account.reload).to have_attributes(status: 'ai_disabled', billing_ai_hold_reasons: ['token_payment_missing'])
      expect(account.billing_events.pluck(:event)).to eq(%w[token_payment_missing_started ai_disabled_by_billing])
    end

    it 'gives the AI back once a payment method is registered' do
      run_on('01')
      run_on('06')

      Billing::TokenPaymentMethod.new(account.reload).allow_boleto!(true)

      expect(account.reload).to have_attributes(status: 'active', token_payment_missing_since: nil)
    end

    it 'leaves out accounts with a payment method, with token billing off or with the AI off' do
      card = create(:account, token_payment_method: :card)
      boleto = create(:account, token_payment_method: :boleto)
      not_billed = create(:account, token_billing_enabled: false)
      ai_off = create(:account, status: :ai_disabled)

      run_on('01')

      expect(described_class.missing).to contain_exactly(account)
      [card, boleto, not_billed, ai_off].each { |other| expect(other.reload.token_payment_missing_since).to be_nil }
    end

    it 'lets go of an account whose token billing was turned off' do
      run_on('01')
      run_on('06')
      account.update!(token_billing_enabled: false)

      run_on('07')

      expect(account.reload).to be_active
    end
  end
end
