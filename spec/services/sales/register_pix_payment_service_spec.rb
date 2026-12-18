require 'rails_helper'

RSpec.describe Sales::RegisterPixPaymentService do
  let(:client) { instance_double(Integrations::Stripe::Client) }
  let(:terms_version) { create(:terms_version) }
  let(:quote) do
    create(:sales_quote, status: :signed, payment_method: :pix, billing_cycle: :semiannual, total_amount: 478_800,
                         prospect_name: 'Felicia Macedo', prospect_email: 'felicia@exemplo.com', company_name: 'Clínica Cinco')
  end

  before do
    allow(client).to receive_messages(create_customer: Struct.new(:id).new('cus_9'), create_invoice: Struct.new(:id).new('in_9'))
    allow(client).to receive(:update_customer)
    allow(client).to receive(:list_tax_ids).and_return(Struct.new(:data).new([]))
    allow(client).to receive(:pay_invoice_out_of_band)
  end

  it 'settles the sale in stripe, creates the account and opens the next period' do
    result = described_class.new(quote: quote, paid_via: 'inter', client: client).perform

    expect(client).to have_received(:pay_invoice_out_of_band).with('in_9', paid_via: 'inter')
    # Payment and conversion happen in the same call, so the proposal lands on
    # its final state rather than pausing at `paid`.
    expect(result.quote).to have_attributes(status: 'converted', stripe_customer_id: 'cus_9', stripe_invoice_id: 'in_9')
    expect(result.account.name).to eq('Clínica Cinco')
    expect(result.renewal.due_on).to eq(Date.current + 6.months)
    # The period starts from the cycle's full amount; the renewal page prices
    # it again at the list price in force (Billing::RenewalPricing).
    expect(result.renewal.amount).to eq(478_800)
  end

  # The Stripe invoice on a PIX proposal has to bill the "à vista" figure
  # the customer already agreed to on the proposal — not the list total.
  # For an annual plan the PIX percent is 10%; the invoice unit_amount
  # follows.
  it 'invoices the PIX-discounted amount, not the list total' do
    quote.update!(billing_cycle: :annual, total_amount: 1_512_112) # R$ 15.121,12
    described_class.new(quote: quote, paid_via: 'inter', client: client).perform

    expect(client).to have_received(:create_invoice).with(
      hash_including(items: [hash_including(unit_amount: 1_512_112 - 151_211)])
    )
  end

  it 'records where the money came in' do
    described_class.new(quote: quote, paid_via: 'asaas', client: client).perform

    event = quote.events.find_by(event: 'pix_payment_registered')
    expect(event.metadata['paid_via']).to eq('asaas')
  end

  # The paid-side CRM write on the deal task is what the finance team fills
  # by hand today.
  it 'enqueues the ClickUp CRM sync for the paid-fields phase' do
    expect { described_class.new(quote: quote, paid_via: 'inter', client: client).perform }
      .to have_enqueued_job(Sales::ClickupCrmSyncJob).with(quote.id, 'paid_fields')
  end

  # The implantation and "negócio fechado" wait for the token card too.
  it 'holds the implantation while the token card is missing' do
    expect { described_class.new(quote: quote, paid_via: 'inter', client: client).perform }
      .not_to have_enqueued_job(Sales::AccountCreatedWebhookJob)
  end

  it 'closes the deal and starts the implantation when the tokens were settled first' do
    quote.update!(token_card_waived_at: Time.current)

    expect { described_class.new(quote: quote, paid_via: 'inter', client: client).perform }
      .to have_enqueued_job(Sales::AccountCreatedWebhookJob).with(quote.id)
      .and have_enqueued_job(Sales::ClickupCrmSyncJob).with(quote.id, 'closed')
  end

  it 'refuses a proposal that is being paid by card' do
    quote.update!(payment_method: :card)

    expect { described_class.new(quote: quote, paid_via: 'inter', client: client).perform }
      .to raise_error(described_class::InvalidTransition, /não é de pagamento por PIX/)
  end

  # The button is on a list that somebody may have open in two tabs.
  it 'refuses a sale that already became an account' do
    described_class.new(quote: quote, paid_via: 'inter', client: client).perform

    expect { described_class.new(quote: quote.reload, paid_via: 'inter', client: client).perform }
      .to raise_error(described_class::InvalidTransition, /já foi paga/)
  end
end
