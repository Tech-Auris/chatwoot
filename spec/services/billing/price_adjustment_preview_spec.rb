require 'rails_helper'

RSpec.describe Billing::PriceAdjustmentPreview do
  include StripeBillingHelpers

  subject(:preview) { described_class.new(product_id: 'prod_plan', old_unit_amount: 50_000, new_unit_amount: 55_000, client: client) }

  let(:client) { instance_double(Integrations::Stripe::Client) }
  let(:subscriptions) { [] }
  let(:products) { [] }

  before do
    allow(client).to receive_messages(list_subscriptions: subscriptions, retrieve_products: products)
  end

  def quote_with_plan(billing_cycle: :monthly, product_id: 'prod_plan', quantity: 1)
    create(:sales_quote, billing_cycle: billing_cycle).tap do |quote|
      create(:sales_quote_item, sales_quote: quote, name: 'Plano Auris', stripe_product_id: product_id,
                                quantity: quantity, recurring_interval: 'month', kind: :plan)
    end
  end

  context 'with a proposal subscription and a 10% discount' do
    let(:account) { create(:account, name: 'Sorriso Vivo', stripe_customer_id: 'cus_1') }
    let(:quote) { quote_with_plan }
    let(:products) { [stripe_product('prod_inline_1', 'Plano Auris'), stripe_product('prod_inline_2', 'Profissional adicional')] }
    let(:subscriptions) do
      [stripe_subscription(id: 'sub_1', customer: account.stripe_customer_id, metadata: { sales_quote_id: quote.id.to_s },
                           lines: [stripe_line(id: 'si_plan', product: 'prod_inline_1', unit_amount: 45_000),
                                   stripe_line(id: 'si_addon', product: 'prod_inline_2', unit_amount: 9_000)])]
    end

    it 'raises only the plan line, keeping the discount' do
      expect(preview.rows).to contain_exactly(
        include(account_id: account.id, stripe_subscription_id: 'sub_1', stripe_subscription_item_id: 'si_plan',
                old_amount: 45_000, new_amount: 49_500, state: 'ok', manual: false)
      )
    end
  end

  context 'with a negotiated amount' do
    let(:account) { create(:account, stripe_customer_id: 'cus_1') }
    let(:quote) { quote_with_plan }
    let(:products) { [stripe_product('prod_inline_1', 'Plano Auris')] }
    let(:subscriptions) do
      [stripe_subscription(id: 'sub_1', customer: account.stripe_customer_id, metadata: { sales_quote_id: quote.id.to_s },
                           lines: [stripe_line(id: 'si_plan', product: 'prod_inline_1', unit_amount: 38_333)])]
    end

    it 'grows the amount in the same proportion as the table, rounded to the cent' do
      expect(preview.rows.first).to include(old_amount: 38_333, new_amount: 42_166)
    end
  end

  context 'with a manual subscription on the catalog price' do
    let(:account) { create(:account, stripe_customer_id: 'cus_1') }
    let(:subscriptions) do
      [stripe_subscription(id: 'sub_1', customer: account.stripe_customer_id,
                           lines: [stripe_line(id: 'si_plan', product: 'prod_plan', unit_amount: 50_000),
                                   stripe_line(id: 'si_addon', product: 'prod_addon', unit_amount: 10_000)])]
    end

    it 'picks the line priced from the product' do
      expect(preview.rows.first).to include(stripe_subscription_item_id: 'si_plan', old_amount: 50_000,
                                            new_amount: 55_000, state: 'ok', manual: true)
    end
  end

  context 'with a manual subscription that bills everything on one free line' do
    let(:account) { create(:account, stripe_customer_id: 'cus_1') }
    let(:products) { [stripe_product('prod_custom', 'Auris completo')] }
    let(:subscriptions) do
      [stripe_subscription(id: 'sub_1', customer: account.stripe_customer_id,
                           lines: [stripe_line(id: 'si_all', product: 'prod_custom', unit_amount: 38_000)])]
    end

    it 'asks for a review, suggesting the adjusted line' do
      row = preview.rows.first

      expect(row).to include(state: 'review', stripe_subscription_item_id: 'si_all', old_amount: 38_000, new_amount: 41_800)
      expect(row[:lines]).to contain_exactly(include(stripe_subscription_item_id: 'si_all', name: 'Auris completo'))
    end
  end

  context 'with subscriptions that are not part of the raise' do
    let(:account) { create(:account, stripe_customer_id: 'cus_1') }
    let(:other_plan_quote) { quote_with_plan(product_id: 'prod_other') }
    let(:annual_quote) { quote_with_plan(billing_cycle: :annual) }
    let(:subscriptions) do
      line = [stripe_line(id: 'si', product: 'prod_plan', unit_amount: 50_000)]
      [
        stripe_subscription(id: 'sub_canceled', customer: 'cus_1', status: 'canceled', lines: line),
        stripe_subscription(id: 'sub_yearly', customer: 'cus_1',
                            lines: [stripe_line(id: 'si', product: 'prod_plan', unit_amount: 1, interval: 'year')]),
        stripe_subscription(id: 'sub_schedule', customer: 'cus_1', schedule: 'sub_sched_1', lines: line),
        stripe_subscription(id: 'sub_leaving', customer: 'cus_1', cancel_at_period_end: true, lines: line),
        stripe_subscription(id: 'sub_other_plan', customer: 'cus_1', metadata: { sales_quote_id: other_plan_quote.id.to_s }, lines: line),
        stripe_subscription(id: 'sub_annual', customer: 'cus_1', metadata: { sales_quote_id: annual_quote.id.to_s }, lines: line),
        stripe_subscription(id: 'sub_unlinked', customer: 'cus_nobody', lines: line)
      ]
    end

    before { account }

    it 'leaves them out and counts the unlinked ones' do
      expect(preview.rows).to be_empty
      expect(preview.unlinked_count).to eq(1)
    end
  end
end
