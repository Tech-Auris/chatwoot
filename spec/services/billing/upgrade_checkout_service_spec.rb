require 'rails_helper'

RSpec.describe Billing::UpgradeCheckoutService do
  let(:account) { create(:account, stripe_customer_id: 'cus_1') }
  let(:quote) do
    create(:sales_quote, account: account, prospect_document: '52998224725', prospect_email: 'dono@clinica.com',
                         asaas_customer_id: 'cus_asaas_1')
  end
  let(:catalog) { instance_double(Billing::UpgradeCatalog) }
  let(:professional) do
    { stripe_product_id: 'prod_prof', stripe_price_id: 'price_prof_year', name: 'Profissional adicional', kind: 'recurring',
      unit_amount: 108_000 }
  end
  let(:training) do
    { stripe_product_id: 'prod_train', stripe_price_id: 'price_train', name: 'Treinamento', kind: 'one_off', unit_amount: 120_000 }
  end

  before do
    travel_to Date.new(2026, 12, 10)
    allow(catalog).to receive(:find) { |id| [professional, training].find { |item| item[:stripe_price_id] == id } }
  end

  def subscribe(payment_method:, billing_cycle: 'annual')
    create(:account_subscription, account: account, sales_quote: quote, billing_cycle: billing_cycle,
                                  payment_method: payment_method, cycle_started_on: Date.new(2026, 11, 15))
  end

  def service(kind:, lines:, **)
    described_class.new(account: account, kind: kind, lines: lines, catalog: catalog, **)
  end

  describe '#preview' do
    it 'prices a recurring add-on up to the renewal' do
      subscribe(payment_method: 'pix')

      result = service(kind: 'recurring', lines: [{ price_id: 'price_prof_year', quantity: 1 }]).preview

      expect(result).to include(months_remaining: 11, amount: 99_000, pix_amount: 89_925, max_installments: 11,
                                stripe_recurring: false, renews_on: Date.new(2027, 11, 15))
    end

    it 'prices a tiered add-on after the units the customer already holds' do
      subscription = subscribe(payment_method: 'pix')
      subscription.items.create!(stripe_product_id: 'prod_prof', name: 'Profissionais', kind: 'addon', quantity: 7, unit_amount: 63_720)
      tiered = professional.merge(unit_amount: 63_720, tiers_mode: 'graduated',
                                  tiers: [{ up_to: 8, unit_amount: 63_720, flat_amount: 0 }, { up_to: nil, unit_amount: 31_320, flat_amount: 0 }])
      allow(catalog).to receive(:find).and_return(tiered)

      result = service(kind: 'recurring', lines: [{ price_id: 'price_prof_year', quantity: 2 }]).preview

      expect(result[:items]).to eq([professional.except(:kind).merge(unit_amount: 47_520, quantity: 2)])
      expect(result).to include(months_remaining: 11, amount: 87_120)
    end

    it 'refuses an item of the other kind' do
      subscribe(payment_method: 'pix')

      expect { service(kind: 'recurring', lines: [{ price_id: 'price_train', quantity: 1 }]).preview }
        .to raise_error(described_class::Error)
    end
  end

  describe '#perform' do
    it 'opens a PIX cob for the discounted amount' do
      subscribe(payment_method: 'pix')
      inter = instance_double(Integrations::Inter::Client, configured?: true)
      allow(Integrations::Inter::Client).to receive(:new).and_return(inter)
      InstallationConfig.where(name: 'INTER_PIX_KEY').first_or_create!(value: 'pix@auris.com.br')
      GlobalConfig.clear_cache
      allow(inter).to receive(:create_cob).and_return('txid' => 'aurisupgtx', 'pixCopiaECola' => '000201...')

      order = service(kind: 'recurring', lines: [{ price_id: 'price_prof_year', quantity: 1 }], payment_method: 'pix').perform

      expect(inter).to have_received(:create_cob).with(hash_including(value_cents: 89_925, expiration_seconds: 3.days.to_i))
      expect(order).to have_attributes(status: 'pending', payment_method: 'pix', charge_amount: 89_925, inter_txid: 'aurisupgtx',
                                       inter_pix_payload: '000201...')
    end

    it 'opens an AsaaS card book of up to the months remaining' do
      subscribe(payment_method: 'pix')
      asaas = instance_double(Integrations::Asaas::Client)
      allow(Integrations::Asaas::Client).to receive(:new).and_return(asaas)
      allow(asaas).to receive(:create_installment).and_return('id' => 'ins_1')
      allow(asaas).to receive(:list_installment_payments).and_return([{ 'dueDate' => '2026-12-13', 'invoiceUrl' => 'https://asaas/i/1' }])

      order = service(kind: 'recurring', lines: [{ price_id: 'price_prof_year', quantity: 1 }], payment_method: 'card',
                      installments: 11).perform

      expect(asaas).to have_received(:create_installment)
        .with(hash_including(customer_id: 'cus_asaas_1', billing_type: 'CREDIT_CARD', total_value_cents: 99_000, installment_count: 11))
      expect(order).to have_attributes(asaas_installment_id: 'ins_1', asaas_invoice_url: 'https://asaas/i/1', installments: 11)
    end

    it 'refuses more parcels than a one-off allows' do
      subscribe(payment_method: 'pix')

      expect do
        service(kind: 'one_off', lines: [{ price_id: 'price_train', quantity: 1 }], payment_method: 'card', installments: 3).perform
      end.to raise_error(described_class::Error, /2x/)
    end

    it 'adds a recurring add-on to the Stripe card subscription and releases it at once' do
      subscription = subscribe(payment_method: 'card', billing_cycle: 'monthly')
      subscription.update!(stripe_subscription_id: 'sub_1')
      monthly = professional.merge(stripe_price_id: 'price_prof_month', unit_amount: 10_000)
      allow(catalog).to receive(:find).and_return(monthly)
      stripe = instance_double(Integrations::Stripe::Client)
      allow(Integrations::Stripe::Client).to receive(:new).and_return(stripe)
      allow(stripe).to receive(:retrieve_subscription)
        .and_return({ 'id' => 'sub_1', 'schedule' => nil,
                      'items' => { 'data' => [{ 'price' => { 'recurring' => { 'interval' => 'month', 'interval_count' => 1 } } }] } })
      allow(stripe).to receive(:create_subscription_item)
      allow(stripe).to receive(:create_invoice)

      order = service(kind: 'recurring', lines: [{ price_id: 'price_prof_month', quantity: 2 }]).perform

      expect(stripe).to have_received(:create_subscription_item).with(
        subscription_id: 'sub_1', quantity: 2, proration_behavior: 'create_prorations',
        price_data: { currency: 'brl', product: 'prod_prof', unit_amount: 10_000, recurring: { interval: 'month', interval_count: 1 } }
      )
      expect(stripe).not_to have_received(:create_invoice)
      expect(order).to have_attributes(status: 'paid', payment_method: 'stripe', amount: 20_000)
      expect(subscription.items.find_by(stripe_product_id: 'prod_prof').quantity).to eq(2)
    end

    it 'cancels the order when the card subscription is not found in Stripe' do
      subscribe(payment_method: 'card', billing_cycle: 'monthly')
      allow(catalog).to receive(:find).and_return(professional.merge(unit_amount: 10_000))
      stripe = instance_double(Integrations::Stripe::Client, list_subscriptions: [])
      allow(Integrations::Stripe::Client).to receive(:new).and_return(stripe)

      expect { service(kind: 'recurring', lines: [{ price_id: 'price_prof_year', quantity: 1 }]).perform }
        .to raise_error(described_class::Error)
      expect(account.upgrade_orders.last.status).to eq('cancelled')
      expect(account.account_subscription.items).to be_empty
    end
  end
end
