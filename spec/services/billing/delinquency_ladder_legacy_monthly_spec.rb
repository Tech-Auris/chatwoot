require 'rails_helper'

# The track of the older monthly customers: warned on day 0, AI off on day 3,
# suspended on day 10.
RSpec.describe Billing::DelinquencyLadder do
  include LegacyMonthlyStripeHelpers

  let(:account) { create(:account, stripe_customer_id: 'cus_1') }
  let(:noon) { Time.zone.parse('2026-11-10 12:00 -03:00') }
  let(:open_invoices) { [] }
  let(:stripe) { instance_double(Integrations::Stripe::Client) }

  def ladder
    described_class.new(account.reload)
  end

  def start!
    ladder.start!(invoice: subscription_invoice, track: 'legacy_monthly')
  end

  def on_day(day)
    travel_to(noon + day.days)
  end

  def notices
    enqueued_jobs.select { |job| job['job_class'] == 'Billing::OverdueNoticeJob' }.map { |job| job['arguments'][1] }
  end

  before do
    allow(Integrations::Stripe::Client).to receive(:new).and_return(stripe)
    allow(stripe).to receive(:list_subscriptions).with(customer_id: 'cus_1').and_return([monthly_subscription])
    allow(stripe).to receive(:open_invoices).with(subscription_id: 'sub_1') { open_invoices }
    on_day(0)
  end

  it 'only warns on day 0, keeping the AI on' do
    start!

    expect(account.reload).to have_attributes(status: 'active', billing_overdue_since: Time.current, billing_ladder_track: 'legacy_monthly',
                                              billing_invoice_url: 'https://invoice.stripe.com/in_1')
    expect(ladder).to have_attributes(stage: 'warning', ai_off_on: Date.new(2026, 11, 13), suspension_on: Date.new(2026, 11, 20))
    expect(account.billing_events.sole.metadata).to include('amount' => 59_900, 'collection_method' => 'send_invoice')
  end

  it 'turns the AI off on day 3 and suspends on day 10, with each notice once' do
    start!
    statuses = (1..11).map do |day|
      on_day(day)
      ladder.advance!
      account.reload.status
    end

    expect(statuses).to eq((%w[active] * 2) + (%w[ai_disabled] * 7) + (%w[suspended] * 2))
    # The notice service drops a kind already sent in the cycle.
    expect(notices.uniq).to eq(%w[warning ai_disabled reminder last_day suspended])
    expect(notices.count('ai_disabled')).to eq(1)
  end

  it 'counts the days on the customers calendar' do
    start!
    travel_to(Time.zone.parse('2026-11-13 07:00 -03:00'))
    ladder.advance!

    expect(account.reload).to be_ai_disabled
  end

  it 'respects a status the team set by hand' do
    start!
    account.reload.ai_disabled_with_message!
    on_day(3)
    ladder.advance!
    on_day(10)
    ladder.advance!

    expect(account.reload).to be_ai_disabled_with_message
    expect(ladder.stage).to eq('manual')
    expect(notices).to eq(%w[warning])
  end

  it 'sends no "AI off" notice to an account found with the AI off, and still suspends it' do
    account.ai_disabled!
    start!
    on_day(3)
    ladder.advance!
    expect(notices).to eq(%w[warning])

    on_day(10)
    ladder.advance!
    expect(account.reload).to be_suspended
  end

  [0, 4, 12].each do |day|
    it "gives the account back when it pays on day #{day}" do
      start!
      (1..day).each do |passed|
        on_day(passed)
        ladder.advance!
      end

      ladder.settle!(invoice: subscription_invoice(status: 'paid'))

      expect(account.reload).to have_attributes(status: 'active', billing_overdue_since: nil, billing_ladder_track: nil, billing_hold_status: nil)
      expect(notices.last).to eq('paid')
    end
  end

  it 'gives the account back without saying it paid when the invoice was voided' do
    start!
    ladder.settle!(invoice: subscription_invoice(status: 'void'))

    expect(account.reload).not_to be_billing_overdue
    expect(notices).to eq(%w[warning])
  end

  it 'stays on the ladder while the subscription has another overdue invoice' do
    start!
    open_invoices.push(subscription_invoice(id: 'in_2'))
    ladder.settle!(invoice: subscription_invoice(status: 'paid'))
    expect(account.reload).to be_billing_overdue

    open_invoices.replace([subscription_invoice(id: 'in_3', due_date: 5.days.from_now.to_i)])
    ladder.settle!(invoice: subscription_invoice(status: 'paid'))
    expect(account.reload).not_to be_billing_overdue
  end

  describe 'with the tokens late too' do
    it 'lets the tokens turn the AI off, and give it back, in the warning days' do
      start!
      on_day(1)
      expect(ladder.hold!(:token_overdue)).to be(true)
      expect(account.reload).to be_ai_disabled

      on_day(2)
      expect(ladder.release!(:token_overdue)).to be(true)
      expect(account.reload).to be_active

      on_day(3)
      ladder.advance!
      expect(account.reload).to be_ai_disabled
    end

    it 'keeps the AI off for the license when the tokens are paid after day 3' do
      start!
      on_day(1)
      ladder.hold!(:token_overdue)
      on_day(3)
      ladder.advance!
      on_day(4)

      expect(ladder.release!(:token_overdue)).to be(false)
      expect(account.reload).to be_ai_disabled

      ladder.settle!(invoice: subscription_invoice(status: 'paid'))
      expect(account.reload).to be_active
    end

    it 'keeps the AI off for the tokens when the license is paid first' do
      ladder.hold!(:token_overdue)
      start!
      expect(account.reload).to be_ai_disabled

      ladder.settle!(invoice: subscription_invoice(status: 'paid'))
      expect(account.reload).to have_attributes(status: 'ai_disabled', billing_overdue_since: nil)

      ladder.release!(:token_overdue)
      expect(account.reload).to be_active
    end
  end
end
