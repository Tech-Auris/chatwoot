require 'rails_helper'

RSpec.describe Billing::RenewalReminderJob do
  let(:account) { create(:account) }
  let(:today) { LicenseRenewal.today }

  def period(days_left, **attrs)
    create(:license_renewal, account: account, sales_quote: nil, due_on: today + days_left, **attrs)
  end

  it 'sends the 15, 5 and 1 day notices once each' do
    renewal = period(15)

    expect { described_class.perform_now }.to have_enqueued_job(Billing::RenewalNoticeJob)
      .with(account.id, 'renewal_15', renewal.due_on.iso8601, renewal.id)
    expect { described_class.perform_now }.not_to have_enqueued_job(Billing::RenewalNoticeJob)

    renewal.update!(due_on: today + 5)
    expect { described_class.perform_now }.to have_enqueued_job(Billing::RenewalNoticeJob).with(account.id, 'renewal_5', anything, renewal.id)

    renewal.update!(due_on: today + 1)
    expect { described_class.perform_now }.to have_enqueued_job(Billing::RenewalNoticeJob).with(account.id, 'renewal_1', anything, renewal.id)
  end

  it 'stays quiet more than 15 days ahead and once the period is paid' do
    period(20)
    period(3, status: :paid, paid_at: Time.current)

    expect { described_class.perform_now }.not_to have_enqueued_job(Billing::RenewalNoticeJob)
  end

  it 'puts the account on the delinquency ladder on the due date, with the renewal page to pay' do
    renewal = period(0)

    described_class.perform_now

    expect(account.reload).to have_attributes(status: 'ai_disabled', billing_invoice_url: renewal.public_url)
    expect(account.billing_overdue_since).to be_present
    expect(renewal.reload.reminders_sent).to have_key('ladder')
  end

  it 'only reminds a semiannual or annual recurring card 15 days before Stripe charges it' do
    create(:account_subscription, account: account, payment_method: 'card_recurring', billing_cycle: 'annual',
                                  cycle_started_on: today + 10 - 12.months)
    create(:account_subscription, account: create(:account), payment_method: 'card_recurring', billing_cycle: 'monthly',
                                  cycle_started_on: today + 10 - 1.month)

    expect { described_class.perform_now }.to have_enqueued_job(Billing::RenewalNoticeJob)
      .with(account.id, 'renewal_card_recurring', (today + 10).iso8601).exactly(:once)
  end
end
