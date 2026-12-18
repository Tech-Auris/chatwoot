require 'rails_helper'

RSpec.describe Billing::RegisterLegacySubscriptionService do
  let(:client) { instance_double(Integrations::Stripe::Client) }
  let(:account) { create(:account, stripe_customer_id: 'cus_1') }
  let(:user) { create(:super_admin, name: 'Gustavo') }
  let(:today) { LicenseRenewal.today }
  let(:subscriptions) { [] }
  let(:plan_prices) { [price('year', 1, 600_000), price('month', 1, 59_900)] }
  let(:items) do
    [{ name: 'Plano Auris', kind: 'plan', stripe_product_id: 'prod_plan', quantity: 1, unit_amount: 500_000 },
     { name: 'Profissional adicional', kind: 'addon', stripe_product_id: 'prod_prof', quantity: 2, unit_amount: 80_000 }]
  end

  def price(interval, count, unit_amount)
    Stripe::Price.construct_from(active: true, recurring: { interval: interval, interval_count: count }, unit_amount: unit_amount)
  end

  def stripe_subscription(**attributes)
    Stripe::Subscription.construct_from({ id: 'sub_1', status: 'active', cancel_at_period_end: false, cancel_at: nil }.merge(attributes))
  end

  def service(**overrides)
    described_class.new(account: account, user: user, client: client, billing_cycle: 'annual', payment_method: 'pix',
                        due_on: today + 30, items: items, **overrides)
  end

  before do
    allow(client).to receive(:list_subscriptions).with(customer_id: 'cus_1') { subscriptions }
    allow(client).to receive(:list_prices).with(product_id: 'prod_plan') { Stripe::ListObject.construct_from(data: plan_prices) }
    allow(client).to receive(:list_prices).with(product_id: 'prod_prof').and_return(Stripe::ListObject.construct_from(data: []))
  end

  describe '#perform' do
    it 'registers the subscription at the list price and opens the period on the informed date' do
      renewal = service.perform

      subscription = account.reload.account_subscription
      expect(subscription).to have_attributes(billing_cycle: 'annual', payment_method: 'pix', sales_quote_id: nil,
                                              cycle_started_on: today + 30 - 12.months)
      expect(subscription.items.order(:id).map { |item| [item.name, item.kind, item.quantity, item.unit_amount] })
        .to eq([['Plano Auris', 'plan', 1, 600_000], ['Profissional adicional', 'addon', 2, 80_000]])
      expect(renewal.reload).to have_attributes(status: 'pending', due_on: today + 30, amount: 760_000, amount_override: nil)
      expect(account.billing_events.sole).to have_attributes(event: 'renewal_subscription_registered')
      expect(account.billing_events.sole.metadata).to include('license_renewal_id' => renewal.id, 'user_name' => 'Gustavo')
    end

    it 'applies the negotiated amount with its reason' do
      renewal = service(amount_override: 700_000, override_reason: 'Combinado com o Gustavo').perform

      expect(renewal.reload).to have_attributes(amount_override: 700_000, override_reason: 'Combinado com o Gustavo')
      expect(account.billing_events.pluck(:event)).to contain_exactly('renewal_subscription_registered', 'renewal_amount_adjusted')
    end

    # 31/08 minus six months is 28/02, and 28/02 plus six months is 28/08.
    it 'keeps the informed due date at the end of a month' do
      travel_to(Time.zone.local(2027, 1, 10, 12)) do
        expect(service(billing_cycle: 'semiannual', due_on: Date.new(2027, 8, 31)).perform.reload.due_on).to eq(Date.new(2027, 8, 31))
      end
    end

    it 'leaves nothing behind when a step fails' do
      allow(Billing::LicenseRenewalService).to receive(:open_period).and_raise(ActiveRecord::StatementInvalid)

      expect { service.perform }.to raise_error(ActiveRecord::StatementInvalid)
      expect(AccountSubscription.exists?(account_id: account.id)).to be(false)
      expect(AccountSubscriptionItem.count).to eq(0)
    end

    it 'sends the three notices and only then starts the ladder' do
      service.perform
      notices = []
      allow(Billing::RenewalNoticeJob).to receive(:perform_later) { |_account_id, kind, *_rest| notices << kind }

      (0..29).each { |day| travel_to(Time.current.noon + day.days) { Billing::RenewalReminderJob.perform_now } }

      expect(notices).to eq(%w[renewal_15 renewal_5 renewal_1])
      expect(account.reload).to have_attributes(status: 'active', billing_overdue_since: nil)
    end
  end

  describe 'what refuses the registration' do
    def expect_refusal(message, **overrides)
      expect { service(**overrides).perform }.to raise_error(described_class::Invalid, message)
      expect(LicenseRenewal.count).to eq(0)
    end

    it 'refuses a due date that is not in the future' do
      expect_refusal(/data futura/, due_on: today)
    end

    it 'refuses incomplete data' do
      expect_refusal(/vencimento/, due_on: nil)
      expect_refusal(/ciclo/, billing_cycle: 'monthly')
      expect_refusal(/forma de pagamento/, payment_method: 'card_recurring')
      expect_refusal(/plano/, items: [])
      expect_refusal(/motivo/, amount_override: 700_000)
      expect_refusal(/maior que zero/, amount_override: 0, override_reason: 'x')
    end

    it 'refuses a line with no list price and no typed price' do
      expect_refusal(/Informe o preço de Profissional adicional/, items: [items.first, items.last.merge(unit_amount: nil)])
    end

    it 'refuses an account with no Stripe customer' do
      account.update!(stripe_customer_id: nil)

      expect_refusal(/Vínculos/)
    end

    it 'refuses while Stripe renews the subscription by itself' do
      %w[active trialing past_due].each do |status|
        subscriptions.replace([stripe_subscription(status: status)])
        expect_refusal(/cobrar em dobro/)
      end
    end

    it 'accepts a subscription cancelled or scheduled to be' do
      subscriptions.push(stripe_subscription(cancel_at_period_end: true), stripe_subscription(cancel_at: 1.month.from_now.to_i),
                         stripe_subscription(status: 'canceled'))

      expect { service.perform }.to change(LicenseRenewal, :count).by(1)
    end

    it 'refuses an account already registered' do
      create(:account_subscription, account: account)

      expect_refusal(/já tem assinatura/)
    end

    it 'refuses an account with an open period' do
      create(:license_renewal, account: account, sales_quote: nil)

      expect { service.perform }.to raise_error(described_class::Invalid, /renovação em aberto/)
    end
  end

  describe '#preview' do
    it 'prices the renewal without writing anything' do
      expect(service(amount_override: 700_000, override_reason: 'x').preview).to eq(
        lines: [{ name: 'Plano Auris', quantity: 1, amount: 600_000 }, { name: 'Profissional adicional', quantity: 2, amount: 160_000 }],
        list_total: 760_000, total: 700_000, days_left: 30, late_notices: false
      )
      expect(AccountSubscription.count).to eq(0)
    end

    it 'tells when part of the notices will not go out' do
      expect(service(due_on: today + 15).preview[:late_notices]).to be(false)
      expect(service(due_on: today + 14).preview[:late_notices]).to be(true)
    end
  end
end
