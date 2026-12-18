require 'rails_helper'

RSpec.describe Sales::CompleteSaleService do
  RSpec::Matchers.define_negated_matcher :not_have_enqueued_job, :have_enqueued_job

  let(:quote) { create(:sales_quote, status: :signed) }

  def complete
    described_class.new(quote: quote).perform
  end

  it 'does nothing while only the token card is settled' do
    quote.update!(token_payment_method_id: 'seti_1')

    expect { complete }.not_to have_enqueued_job
    expect(quote.events.where(event: 'sale_completed')).not_to exist
  end

  it 'does nothing while only the subscription is paid' do
    quote.update!(status: :paid)

    expect { complete }.not_to have_enqueued_job
  end

  it 'closes the deal and starts the implantation with the payment after the token card' do
    quote.update!(token_payment_method_id: 'seti_1')
    quote.update!(status: :converted)

    expect { complete }
      .to have_enqueued_job(Sales::ClickupCrmSyncJob).with(quote.id, 'closed')
      .and have_enqueued_job(Sales::AccountCreatedWebhookJob).with(quote.id)
  end

  it 'closes the deal and starts the implantation with the token card after the payment' do
    quote.update!(status: :converted)
    quote.update!(token_card_waived_at: Time.current)

    expect { complete }
      .to have_enqueued_job(Sales::ClickupCrmSyncJob).with(quote.id, 'closed')
      .and have_enqueued_job(Sales::AccountCreatedWebhookJob).with(quote.id)
  end

  # Webhooks repeat, and both halves can be settled at the same time.
  it 'runs once per sale' do
    quote.update!(status: :converted, token_payment_method_id: 'seti_1')
    complete

    expect { complete }.not_to have_enqueued_job
    expect(quote.events.where(event: 'sale_completed').count).to eq(1)
  end

  # A sale set up before this rule already told n8n when it was paid.
  it 'does not start the implantation twice' do
    quote.update!(status: :converted, token_payment_method_id: 'seti_1')
    quote.events.create!(event: 'account_webhook_sent')

    expect { complete }
      .to have_enqueued_job(Sales::ClickupCrmSyncJob).with(quote.id, 'closed')
      .and(not_have_enqueued_job(Sales::AccountCreatedWebhookJob))
  end
end
