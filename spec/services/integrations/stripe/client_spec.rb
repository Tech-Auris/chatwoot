require 'rails_helper'

RSpec.describe Integrations::Stripe::Client do
  before { GlobalConfig.clear_cache }

  # Stripe SDK objects respond to their fields dynamically, so a verifying
  # double has nothing to verify against — a plain struct stands in for the
  # only field these examples read back.
  def stripe_resource(id)
    Struct.new(:id).new(id)
  end

  describe '#configured?' do
    it 'is false when neither the installation config nor the env var is set' do
      with_modified_env STRIPE_SECRET_KEY: nil do
        expect(described_class.new.configured?).to be false
      end
    end

    it 'reads the key from the installation config' do
      InstallationConfig.create!(name: 'STRIPE_SECRET_KEY', value: 'sk_test_from_config')
      GlobalConfig.clear_cache

      expect(described_class.new.configured?).to be true
    end

    it 'falls back to the env var when the installation config is blank' do
      with_modified_env STRIPE_SECRET_KEY: 'sk_test_from_env' do
        expect(described_class.new.configured?).to be true
      end
    end
  end

  describe 'credential handling' do
    subject(:client) { described_class.new(api_key: 'sk_test_explicit') }

    # The Stripe SDK exposes a process-wide `Stripe.api_key`. Assigning it from
    # a request would leak the credential across threads, so every call must
    # carry the key in its own request options instead.
    it 'passes the key per request instead of assigning the global' do
      allow(Stripe::Account).to receive(:retrieve).and_return(stripe_resource('acct_1'))

      client.account

      # The id has to be an explicit nil: `Account.retrieve` validates a truthy
      # first argument as a string, so an empty hash raises before the call.
      expect(Stripe::Account).to have_received(:retrieve).with(nil, { api_key: 'sk_test_explicit' })
      expect(Stripe.api_key).not_to eq('sk_test_explicit')
    end

    it 'reaches the real SDK signature without raising an argument error' do
      stub_request(:get, 'https://api.stripe.com/v1/account')
        .to_return(status: 200, body: { id: 'acct_1', object: 'account' }.to_json,
                   headers: { 'Content-Type' => 'application/json' })

      expect(client.account.id).to eq('acct_1')
    end
  end

  describe '#key_mode' do
    # The Account resource has no `livemode` attribute (unlike Product and
    # friends), so the environment can only be read off the key.
    it 'reads test and live out of the key' do
      expect(described_class.new(api_key: 'sk_test_123').key_mode).to eq(:test)
      expect(described_class.new(api_key: 'sk_live_123').key_mode).to eq(:live)
      expect(described_class.new(api_key: 'rk_test_123').key_mode).to eq(:test)
    end

    it 'reports unknown instead of assuming live for an unrecognised key' do
      expect(described_class.new(api_key: 'whatever').key_mode).to eq(:unknown)
    end

    it 'raises Unauthorized before touching Stripe when no key is configured' do
      with_modified_env STRIPE_SECRET_KEY: nil do
        allow(Stripe::Account).to receive(:retrieve)

        expect { described_class.new.account }.to raise_error(described_class::Unauthorized)
        expect(Stripe::Account).not_to have_received(:retrieve)
      end
    end
  end

  describe 'error translation' do
    subject(:client) { described_class.new(api_key: 'sk_test_explicit') }

    it 'maps authentication failures to Unauthorized' do
      allow(Stripe::Product).to receive(:list).and_raise(Stripe::AuthenticationError.new('bad key'))

      expect { client.list_products }.to raise_error(described_class::Unauthorized, /bad key/)
    end

    it 'maps invalid requests to InvalidRequest' do
      allow(Stripe::Product).to receive(:create).and_raise(Stripe::InvalidRequestError.new('name required', 'name'))

      expect { client.create_product(name: '') }.to raise_error(described_class::InvalidRequest, /name required/)
    end

    it 'maps connection failures to ProviderUnavailable' do
      allow(Stripe::Product).to receive(:list).and_raise(Stripe::APIConnectionError.new('timeout'))

      expect { client.list_products }.to raise_error(described_class::ProviderUnavailable, /timeout/)
    end
  end

  describe '#archive_product' do
    subject(:client) { described_class.new(api_key: 'sk_test_explicit') }

    # Stripe refuses to delete a product that has prices, and a deleted product
    # would break the invoices referencing it, so archiving is the only sane
    # "delete" the screen can offer.
    it 'flips active to false instead of deleting' do
      allow(Stripe::Product).to receive(:update).and_return(stripe_resource('prod_1'))

      client.archive_product('prod_1')

      expect(Stripe::Product).to have_received(:update).with('prod_1', { active: false }, { api_key: 'sk_test_explicit' })
    end
  end

  describe '#create_price' do
    subject(:client) { described_class.new(api_key: 'sk_test_explicit') }

    it 'sends a recurring price when an interval is given' do
      allow(Stripe::Price).to receive(:create).and_return(stripe_resource('price_1'))

      client.create_price(product_id: 'prod_1', unit_amount: 19_990, currency: 'brl', recurring_interval: 'month')

      expect(Stripe::Price).to have_received(:create).with(
        { product: 'prod_1', unit_amount: 19_990, currency: 'brl', recurring: { interval: 'month' } },
        { api_key: 'sk_test_explicit' }
      )
    end

    it 'sends a one-off price when no interval is given' do
      allow(Stripe::Price).to receive(:create).and_return(stripe_resource('price_1'))

      client.create_price(product_id: 'prod_1', unit_amount: 5000, currency: 'brl')

      expect(Stripe::Price).to have_received(:create).with(
        { product: 'prod_1', unit_amount: 5000, currency: 'brl' },
        { api_key: 'sk_test_explicit' }
      )
    end
  end

  describe '#create_subscription' do
    subject(:client) { described_class.new(api_key: 'sk_test_explicit') }

    # Card charging would fail for every customer who pays by PIX outside
    # Stripe, which is part of the base — billing is by invoice, always.
    it 'bills by invoice instead of charging a card' do
      allow(Stripe::Subscription).to receive(:create).and_return(stripe_resource('sub_1'))

      client.create_subscription(customer_id: 'cus_1', price_id: 'price_1')

      expect(Stripe::Subscription).to have_received(:create).with(
        {
          customer: 'cus_1',
          items: [{ price: 'price_1', quantity: 1 }],
          collection_method: 'send_invoice',
          days_until_due: 7
        },
        { api_key: 'sk_test_explicit' }
      )
    end
  end

  describe '#update_subscription_item' do
    subject(:client) { described_class.new(api_key: 'sk_test_explicit') }

    # A raise must not bill the rest of the current cycle at the new price: the
    # customer was told it starts on the next invoice.
    it 'prices the line inline on the same product and interval, without proration' do
      item = Stripe::SubscriptionItem.construct_from(
        id: 'si_1', price: { currency: 'brl', product: 'prod_1', unit_amount: 45_000, recurring: { interval: 'month', interval_count: 1 } }
      )
      allow(Stripe::SubscriptionItem).to receive(:update).and_return(stripe_resource('si_1'))

      client.update_subscription_item(item, unit_amount: 49_500)

      expect(Stripe::SubscriptionItem).to have_received(:update).with(
        'si_1',
        { price_data: { currency: 'brl', product: 'prod_1', unit_amount: 49_500, recurring: { interval: 'month', interval_count: 1 } },
          proration_behavior: 'none' },
        { api_key: 'sk_test_explicit' }
      )
    end
  end

  describe '#saved_card' do
    subject(:client) { described_class.new(api_key: 'sk_test_explicit') }

    let(:cards) { [stripe_resource('pm_new'), stripe_resource('pm_default')] }

    before do
      allow(Stripe::Customer).to receive(:list_payment_methods)
        .with('cus_1', { type: 'card', limit: 10 }, { api_key: 'sk_test_explicit' }).and_return(Struct.new(:data).new(cards))
    end

    def customer_with_default(payment_method_id)
      Struct.new(:invoice_settings).new(Struct.new(:default_payment_method).new(payment_method_id))
    end

    it 'prefers the customer default card' do
      allow(Stripe::Customer).to receive(:retrieve).and_return(customer_with_default('pm_default'))

      expect(client.saved_card('cus_1').id).to eq('pm_default')
    end

    # The sales flow saves the token card without making it the default.
    it 'falls back to the most recently saved card' do
      allow(Stripe::Customer).to receive(:retrieve).and_return(customer_with_default(nil))

      expect(client.saved_card('cus_1').id).to eq('pm_new')
    end

    it 'is nil for a customer without cards' do
      allow(Stripe::Customer).to receive(:retrieve).and_return(customer_with_default(nil))
      allow(Stripe::Customer).to receive(:list_payment_methods).and_return(Struct.new(:data).new([]))

      expect(client.saved_card('cus_1')).to be_nil
    end
  end

  describe '#create_invoice' do
    subject(:client) { described_class.new(api_key: 'sk_test_explicit') }

    before do
      allow(Stripe::Invoice).to receive(:create).and_return(stripe_resource('in_1'))
      allow(Stripe::InvoiceItem).to receive(:create).and_return(stripe_resource('ii_1'))
      allow(Stripe::Invoice).to receive(:finalize_invoice).and_return(stripe_resource('in_1'))
    end

    # An invoice item created loose sits as "pending" on the customer and is
    # swept into whatever invoice closes next — including the subscription's.
    it 'binds every item to the invoice it just created' do
      client.create_invoice(customer_id: 'cus_1', items: [{ price_id: 'price_1', quantity: 2 }])

      expect(Stripe::InvoiceItem).to have_received(:create).with(
        { customer: 'cus_1', invoice: 'in_1', pricing: { price: 'price_1' }, quantity: 2 },
        { api_key: 'sk_test_explicit' }
      )
    end

    # Only a finalized invoice can be paid or written off; a draft is invisible
    # to the customer and to the write-off.
    it 'finalizes the invoice so it becomes collectible' do
      client.create_invoice(customer_id: 'cus_1', items: [{ price_id: 'price_1' }])

      expect(Stripe::Invoice).to have_received(:finalize_invoice).with('in_1', {}, { api_key: 'sk_test_explicit' })
    end

    it 'emails the finalized invoice when asked to' do
      allow(Stripe::Invoice).to receive(:send_invoice).and_return(stripe_resource('in_1'))

      client.create_invoice(customer_id: 'cus_1', items: [{ price_id: 'price_1' }], send_email: true)

      expect(Stripe::Invoice).to have_received(:send_invoice).with('in_1', {}, { api_key: 'sk_test_explicit' })
    end

    it 'does not email the invoice by default' do
      allow(Stripe::Invoice).to receive(:send_invoice)

      client.create_invoice(customer_id: 'cus_1', items: [{ price_id: 'price_1' }])

      expect(Stripe::Invoice).not_to have_received(:send_invoice)
    end

    context 'with a saved card' do
      let(:options) { { customer_id: 'cus_1', items: [{ price_id: 'price_1' }], payment_method_id: 'pm_1', send_email: true } }

      before { allow(Stripe::Invoice).to receive(:send_invoice) }

      it 'charges the card right away instead of e-mailing a link' do
        allow(Stripe::Invoice).to receive(:pay).and_return(stripe_resource('in_1'))

        client.create_invoice(**options)

        expect(Stripe::Invoice).to have_received(:create).with(
          hash_including(collection_method: 'charge_automatically', default_payment_method: 'pm_1'),
          { api_key: 'sk_test_explicit' }
        )
        expect(Stripe::Invoice).to have_received(:pay).with('in_1', {}, { api_key: 'sk_test_explicit' })
        expect(Stripe::Invoice).not_to have_received(:send_invoice)
      end

      it 'hands back the still-open invoice when the card is declined' do
        allow(Stripe::Invoice).to receive(:pay).and_raise(Stripe::CardError.new('Your card was declined.', nil))
        allow(Stripe::Invoice).to receive(:retrieve).and_return(stripe_resource('in_1'))

        expect(client.create_invoice(**options).id).to eq('in_1')
      end
    end

    it 'sends a free amount in cents with its description' do
      client.create_invoice(
        customer_id: 'cus_1',
        items: [{ description: 'Pacote de tokens', unit_amount: 15_000, quantity: 2 }]
      )

      expect(Stripe::InvoiceItem).to have_received(:create).with(
        { customer: 'cus_1', invoice: 'in_1', amount: 30_000, currency: 'brl', description: 'Pacote de tokens' },
        { api_key: 'sk_test_explicit' }
      )
    end

    it 'bills by invoice and does not let Stripe advance it on its own' do
      client.create_invoice(customer_id: 'cus_1', items: [{ price_id: 'price_1' }], days_until_due: 15)

      expect(Stripe::Invoice).to have_received(:create).with(
        { customer: 'cus_1', collection_method: 'send_invoice', days_until_due: 15, auto_advance: false,
          pending_invoice_items_behavior: 'exclude' },
        { api_key: 'sk_test_explicit' }
      )
    end

    # A charge issued here must carry its own lines and nothing else, whatever
    # another flow may have left pending on that customer.
    it 'keeps items pending on the customer out of this invoice' do
      client.create_invoice(customer_id: 'cus_1', items: [{ price_id: 'price_1' }])

      expect(Stripe::Invoice).to have_received(:create).with(
        hash_including(pending_invoice_items_behavior: 'exclude'), anything
      )
    end

    it 'refuses an invoice with no items instead of issuing an empty one' do
      expect { client.create_invoice(customer_id: 'cus_1', items: []) }
        .to raise_error(described_class::InvalidRequest, /pelo menos um item/)
      expect(Stripe::Invoice).not_to have_received(:create)
    end
  end

  describe 'coupons' do
    subject(:client) { described_class.new(api_key: 'sk_test_explicit') }

    it 'creates a percentage coupon restricted to products' do
      allow(Stripe::Coupon).to receive(:create).and_return(stripe_resource('coupon_1'))

      client.create_coupon(name: 'Parceiro', percent_off: 15, duration: 'forever', product_ids: ['prod_1'])

      expect(Stripe::Coupon).to have_received(:create).with(
        { name: 'Parceiro', duration: 'forever', applies_to: { products: ['prod_1'] }, percent_off: 15.0 },
        { api_key: 'sk_test_explicit' }
      )
    end

    it 'sends a fixed discount in cents with its currency' do
      allow(Stripe::Coupon).to receive(:create).and_return(stripe_resource('coupon_1'))

      client.create_coupon(name: 'Cortesia', amount_off: 5000, duration: 'repeating', duration_in_months: 3)

      expect(Stripe::Coupon).to have_received(:create).with(
        { name: 'Cortesia', duration: 'repeating', duration_in_months: 3, amount_off: 5000, currency: 'brl' },
        { api_key: 'sk_test_explicit' }
      )
    end

    # Stripe refuses a coupon carrying both, and the error it returns says
    # nothing useful about which one to drop.
    it 'refuses a coupon with a percentage and an amount at once' do
      expect { client.create_coupon(name: 'X', percent_off: 10, amount_off: 500) }
        .to raise_error(described_class::InvalidRequest, /percentual ou valor/)
    end

    it 'refuses a coupon with no discount at all' do
      expect { client.create_coupon(name: 'X') }
        .to raise_error(described_class::InvalidRequest, /percentual ou um valor/)
    end
  end

  describe 'applying a coupon' do
    subject(:client) { described_class.new(api_key: 'sk_test_explicit') }

    # `discounts` is the parameter in this API version. The older `coupon` is
    # accepted by the SDK and dropped, which bills the customer full price with
    # nobody the wiser — hence pinning the exact payload.
    it 'discounts a subscription through the discounts parameter' do
      allow(Stripe::Subscription).to receive(:create).and_return(stripe_resource('sub_1'))

      client.create_subscription(customer_id: 'cus_1', price_id: 'price_1', coupon_id: 'coupon_1')

      expect(Stripe::Subscription).to have_received(:create).with(
        hash_including(discounts: [{ coupon: 'coupon_1' }]), { api_key: 'sk_test_explicit' }
      )
    end

    it 'leaves the parameter out when there is no coupon' do
      allow(Stripe::Subscription).to receive(:create).and_return(stripe_resource('sub_1'))

      client.create_subscription(customer_id: 'cus_1', price_id: 'price_1')

      expect(Stripe::Subscription).to have_received(:create).with(
        hash_excluding(:discounts), { api_key: 'sk_test_explicit' }
      )
    end

    it 'discounts an invoice through the same parameter' do
      allow(Stripe::Invoice).to receive(:create).and_return(stripe_resource('in_1'))
      allow(Stripe::InvoiceItem).to receive(:create).and_return(stripe_resource('ii_1'))
      allow(Stripe::Invoice).to receive(:finalize_invoice).and_return(stripe_resource('in_1'))

      client.create_invoice(customer_id: 'cus_1', items: [{ price_id: 'price_1' }], coupon_id: 'coupon_1')

      expect(Stripe::Invoice).to have_received(:create).with(
        hash_including(discounts: [{ coupon: 'coupon_1' }]), { api_key: 'sk_test_explicit' }
      )
    end
  end

  describe '#pay_invoice_out_of_band' do
    subject(:client) { described_class.new(api_key: 'sk_test_explicit') }

    # The payment is registered first and the origin stamped after: a stamp that
    # failed leaves an invoice paid without its source, which is fixable. The
    # reverse would leave an unpaid invoice carrying a source, reading as money
    # that never came in.
    it 'settles the invoice before stamping where the money came in' do
      calls = []
      allow(Stripe::Invoice).to receive(:pay) { calls << :pay }.and_return(stripe_resource('in_1'))
      allow(Stripe::Invoice).to receive(:update) { calls << :update }.and_return(stripe_resource('in_1'))

      client.pay_invoice_out_of_band('in_1', paid_via: 'asaas')

      expect(calls).to eq([:pay, :update])
      expect(Stripe::Invoice).to have_received(:pay).with('in_1', { paid_out_of_band: true }, { api_key: 'sk_test_explicit' })
      expect(Stripe::Invoice).to have_received(:update).with(
        'in_1', { metadata: { 'aurischat_paid_via' => 'asaas' } }, { api_key: 'sk_test_explicit' }
      )
    end

    # An unknown origin would be written to Stripe and silently pollute the
    # answer to "how much came in through each account".
    it 'refuses an origin outside the known ones' do
      allow(Stripe::Invoice).to receive(:pay)

      expect { client.pay_invoice_out_of_band('in_1', paid_via: 'picpay') }
        .to raise_error(described_class::InvalidRequest, /picpay/)
      expect(Stripe::Invoice).not_to have_received(:pay)
    end
  end

  describe '#open_invoices' do
    it 'walks every page of the open invoices of a subscription' do
      page = instance_double(Stripe::ListObject, auto_paging_each: %w[in_1 in_2].each)
      allow(Stripe::Invoice).to receive(:list).with({ status: 'open', subscription: 'sub_1', limit: 100 }, { api_key: 'sk_test_explicit' })
                                              .and_return(page)

      expect(described_class.new(api_key: 'sk_test_explicit').open_invoices(subscription_id: 'sub_1')).to eq(%w[in_1 in_2])
    end
  end

  describe '#charge_subscription_on_card' do
    it 'keeps the card on the subscription, leaving the customer alone' do
      allow(Stripe::Subscription).to receive(:update)

      described_class.new(api_key: 'sk_test_explicit').charge_subscription_on_card('sub_1', payment_method_id: 'pm_1')

      expect(Stripe::Subscription).to have_received(:update)
        .with('sub_1', { collection_method: 'charge_automatically', default_payment_method: 'pm_1' }, { api_key: 'sk_test_explicit' })
    end
  end

  describe '#list_invoices' do
    subject(:client) { described_class.new(api_key: 'sk_test_explicit') }

    it 'sends only the filters it was given' do
      allow(Stripe::Invoice).to receive(:list).and_return(stripe_resource('list'))

      client.list_invoices(status: 'open')

      expect(Stripe::Invoice).to have_received(:list).with(
        { status: 'open', limit: 25 }, { api_key: 'sk_test_explicit' }
      )
    end

    it 'pages with the cursor of the last row already shown' do
      allow(Stripe::Invoice).to receive(:list).and_return(stripe_resource('list'))

      client.list_invoices(starting_after: 'in_9')

      expect(Stripe::Invoice).to have_received(:list).with(
        { limit: 25, starting_after: 'in_9' }, { api_key: 'sk_test_explicit' }
      )
    end
  end
end
