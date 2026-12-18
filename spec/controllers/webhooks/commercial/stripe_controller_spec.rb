require 'rails_helper'

RSpec.describe 'Commercial Stripe webhook', type: :request do
  let(:quote) do
    create(:sales_quote, prospect_name: 'Clínica Cinco', prospect_email: 'contato@clinicacinco.com.br',
                         stripe_customer_id: 'cus_1', status: :signed)
  end

  # Build the payload as a real `Stripe::Event` (not a plain Hash) so the
  # spec exercises the runtime type the gem hands back. A Hash-shaped fake
  # supports `.dig` and hides bugs like the metadata lookup calling `.dig`
  # on a `Stripe::StripeObject` (which does NOT implement it) and blowing up
  # with 500 at the endpoint.
  def event(type: 'checkout.session.completed', mode: 'payment', quote_id: quote.id, session_id: 'cs_1')
    Stripe::Event.construct_from(
      type: type,
      data: { object: { id: session_id, object: 'checkout.session', mode: mode,
                        setup_intent: 'seti_1', metadata: { sales_quote_id: quote_id.to_s } } }
    )
  end

  def post_event(payload)
    allow(Stripe::Webhook).to receive(:construct_event).and_return(payload)
    post '/webhooks/commercial/stripe', params: {}, headers: { 'Stripe-Signature' => 't=1,v1=x' }
  end

  before do
    InstallationConfig.where(name: 'STRIPE_WEBHOOK_SECRET').first_or_create!(value: 'whsec_test')
    GlobalConfig.clear_cache
  end

  describe 'a paid checkout' do
    # Without this, a customer who pays and closes the tab has the money taken
    # and nothing recorded on our side.
    it 'marks the sale as paid and creates the account' do
      post_event(event)

      expect(response).to have_http_status(:ok)
      expect(quote.reload).to have_attributes(status: 'converted')
      expect(quote.account).to be_present
    end

    # Stripe retries until it gets an answer, so the same payment arrives more
    # than once.
    it 'does not create a second account when the event repeats' do
      post_event(event)
      post_event(event)

      expect(Account.count).to eq(1)
    end

    # The paid-side CRM write on the deal task rides Sidekiq so a slow CK
    # write does not slow the customer's confirmation page.
    it 'enqueues the ClickUp CRM sync for the paid-fields phase' do
      expect { post_event(event) }
        .to have_enqueued_job(Sales::ClickupCrmSyncJob).with(quote.id, 'paid_fields')
    end
  end

  describe 'the card an older monthly customer registers' do
    it 'goes to the subscription, and not to the tokens' do
      account = create(:account, stripe_customer_id: 'cus_old')
      payload = Stripe::Event.construct_from(
        type: 'checkout.session.completed',
        data: { object: { id: 'cs_1', mode: 'setup', setup_intent: 'seti_1', customer: 'cus_old', metadata: { legacy_subscription_id: 'sub_1' } } }
      )

      expect { post_event(payload) }.to have_enqueued_job(Billing::LegacySubscriptionCardJob).with(account.id, 'sub_1', 'seti_1')
      expect(account.reload).to be_token_payment_method_none
    end
  end

  describe 'a license renewal paid by recurring card' do
    it 'renews it and keeps the subscription that charges the card from now on' do
      account = create(:account, stripe_customer_id: 'cus_renewal')
      subscription = create(:account_subscription, account: account, payment_method: 'pix')
      renewal = create(:license_renewal, account: account, sales_quote: nil, payment_method: 'card_recurring')
      payload = Stripe::Event.construct_from(
        type: 'checkout.session.completed',
        data: { object: { id: 'cs_r', object: 'checkout.session', mode: 'subscription', subscription: 'sub_r',
                          metadata: { license_renewal_id: renewal.id.to_s } } }
      )

      post_event(payload)

      expect(renewal.reload).to have_attributes(status: 'paid', paid_via: 'stripe')
      expect(subscription.reload).to have_attributes(payment_method: 'card_recurring', stripe_subscription_id: 'sub_r')
      expect(LicenseRenewal.count).to eq(1)
    end
  end

  describe 'the subscriptions on the card' do
    let(:account) { create(:account) }
    let(:stripe) { instance_double(Integrations::Stripe::Client) }

    def invoice_event(type, subscription: 'sub_1')
      Stripe::Event.construct_from(
        type: type,
        data: { object: { id: 'in_1', object: 'invoice', created: 1_794_000_000, customer: 'cus_1',
                          hosted_invoice_url: 'https://invoice.stripe.com/i/in_1',
                          parent: { subscription_details: { subscription: subscription } } } }
      )
    end

    before do
      quote.update!(payment_method: :card_recurring, billing_cycle: :annual)
      allow(Integrations::Stripe::Client).to receive(:new).and_return(stripe)
      allow(stripe).to receive(:list_invoices).and_return(Stripe::ListObject.construct_from(data: []))
    end

    it 'keeps the subscription and plans its renewal when the first charge is paid' do
      payload = event(mode: 'subscription')
      payload['data']['object']['subscription'] = 'sub_1'

      expect { post_event(payload) }.to have_enqueued_job(Sales::CardRecurringScheduleJob).with(quote.id)
      expect(quote.reload).to have_attributes(status: 'converted', stripe_subscription_id: 'sub_1')
    end

    # The monthly card is a subscription too: its later invoices must find
    # their way back to the account.
    it 'keeps the subscription of the monthly card, with no renewal to plan' do
      quote.update!(payment_method: :card, billing_cycle: :monthly)
      payload = event(mode: 'subscription')
      payload['data']['object']['subscription'] = 'sub_monthly'

      expect { post_event(payload) }.not_to have_enqueued_job(Sales::CardRecurringScheduleJob)
      expect(quote.reload.stripe_subscription_id).to eq('sub_monthly')
    end

    context 'with the account already running' do
      before { quote.update!(stripe_subscription_id: 'sub_1', account: account, status: :converted) }

      it 'turns the AI off when a charge fails, once' do
        post_event(invoice_event('invoice.payment_failed'))
        travel(3.days) { post_event(invoice_event('invoice.payment_failed')) }

        expect(account.reload).to have_attributes(status: 'ai_disabled', billing_invoice_url: 'https://invoice.stripe.com/i/in_1')
        expect(account.billing_events.where(event: 'payment_failed', sales_quote: quote).count).to eq(1)
      end

      it 'brings the account back when the charge is paid' do
        post_event(invoice_event('invoice.payment_failed'))
        travel(12.days) { Billing::DelinquencyLadderJob.perform_now }

        post_event(invoice_event('invoice.paid'))

        expect(account.reload).to be_active
        expect(account).not_to be_billing_overdue
      end

      it 'works the same for the monthly card' do
        quote.update!(payment_method: :card, billing_cycle: :monthly)

        post_event(invoice_event('invoice.payment_failed'))

        expect(account.reload).to be_ai_disabled
      end

      it 'ignores invoices of other subscriptions' do
        post_event(invoice_event('invoice.payment_failed', subscription: 'sub_other'))

        expect(response).to have_http_status(:ok)
        expect(account.reload).to be_active
      end
    end
  end

  describe 'a saved card' do
    it 'records the card the token charges will use' do
      post_event(event(mode: 'setup'))

      expect(quote.reload.token_payment_method_id).to eq('seti_1')
    end

    # "Negócio fechado" takes the subscription paid and the token card on file.
    it 'closes the deal when the subscription was already paid' do
      quote.update!(status: :paid)

      expect { post_event(event(mode: 'setup')) }
        .to have_enqueued_job(Sales::ClickupCrmSyncJob).with(quote.id, 'closed')
    end

    it 'does not close the deal while the subscription is unpaid' do
      expect { post_event(event(mode: 'setup')) }
        .not_to have_enqueued_job(Sales::ClickupCrmSyncJob).with(quote.id, 'closed')
    end
  end

  describe 'the token card' do
    let(:account) { create(:account, stripe_customer_id: 'cus_1') }
    let(:stripe) { instance_double(Integrations::Stripe::Client) }

    before do
      allow(Integrations::Stripe::Client).to receive(:new).and_return(stripe)
      allow(stripe).to receive(:retrieve_setup_intent).with('seti_1')
                                                      .and_return(Stripe::SetupIntent.construct_from(payment_method: 'pm_1', customer: 'cus_1'))
      allow(stripe).to receive(:set_default_payment_method)
    end

    it 'saves a card registered in Minha assinatura on the account, as the default card' do
      payload = Stripe::Event.construct_from(
        type: 'checkout.session.completed',
        data: { object: { id: 'cs_2', object: 'checkout.session', mode: 'setup', setup_intent: 'seti_1',
                          metadata: { account_id: account.id.to_s } } }
      )

      post_event(payload)

      expect(account.reload).to have_attributes(token_payment_method: 'card', token_payment_method_id: 'pm_1')
      expect(stripe).to have_received(:set_default_payment_method).with('cus_1', 'pm_1')
    end

    it 'gives the proposal card to the account once the sale is an account' do
      quote.update!(account: account)

      post_event(event(mode: 'setup'))

      expect(account.reload).to have_attributes(token_payment_method: 'card', token_payment_method_id: 'pm_1')
    end
  end

  describe 'a token invoice' do
    let(:account) { create(:account) }
    let!(:token_invoice) do
      account.token_invoices.create!(stripe_invoice_id: 'in_tokens', period: '2026-11', due_on: Date.new(2026, 12, 5),
                                     overdue_notice_at: 5.days.ago, ai_off_at: 1.day.ago)
    end

    def invoice_event(type)
      Stripe::Event.construct_from(type: type, data: { object: { id: 'in_tokens', object: 'invoice',
                                                                 metadata: { aurischat_billing_source: 'token_batch' } } })
    end

    before { Billing::DelinquencyLadder.new(account).hold!(:token_overdue) }

    it 'gives the AI back when it is paid' do
      post_event(invoice_event('invoice.paid'))

      expect(token_invoice.reload).to be_status_paid
      expect(account.reload).to be_active
    end

    it 'lets go of the AI when it is voided' do
      post_event(invoice_event('invoice.voided'))

      expect(token_invoice.reload).to be_status_void
      expect(account.reload).to be_active
    end
  end

  describe 'refusals' do
    # Acting on an unsigned payload would let anybody mark a sale as paid.
    it 'rejects a payload whose signature does not check out' do
      allow(Stripe::Webhook).to receive(:construct_event).and_raise(Stripe::SignatureVerificationError.new('bad', 'sig'))

      post '/webhooks/commercial/stripe', params: {}, headers: { 'Stripe-Signature' => 'forjada' }

      expect(response).to have_http_status(:bad_request)
      expect(quote.reload.status).to eq('signed')
    end

    it 'refuses everything while no signing secret is configured' do
      InstallationConfig.where(name: 'STRIPE_WEBHOOK_SECRET').first.update!(value: '')
      GlobalConfig.clear_cache

      post '/webhooks/commercial/stripe', params: {}, headers: { 'Stripe-Signature' => 't=1,v1=x' }

      expect(response).to have_http_status(:bad_request)
    end

    it 'ignores an event about a proposal it does not know' do
      post_event(event(quote_id: 999_999))

      expect(response).to have_http_status(:ok)
    end

    it 'ignores event types it does not handle' do
      post_event(event(type: 'invoice.paid'))

      expect(quote.reload.status).to eq('signed')
    end
  end
end
