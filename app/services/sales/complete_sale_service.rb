# A sale is complete when the subscription is paid and the token usage has a
# way to be charged (a card saved, or the boleto the team allowed). Only then
# the CRM card goes to "negócio fechado" and n8n is told to start the
# implantation (`account.created`).
#
# Called from every place that settles one of the two, in any order. Webhooks
# repeat and both halves can land at once, so the proposal is locked and the
# outcome recorded as an event: the second call finds it and does nothing.
class Sales::CompleteSaleService
  EVENT = 'sale_completed'.freeze

  def initialize(quote:)
    @quote = quote
  end

  def perform
    quote.with_lock do
      next unless quote.sale_complete?
      next if quote.events.exists?(event: EVENT)

      quote.events.create!(event: EVENT)
      Sales::ClickupCrmSyncJob.perform_later(quote.id, 'closed')
      # A sale already set up before this rule (the webhook went out with the
      # payment) must not create the Drive folders and the clinic twice.
      Sales::AccountCreatedWebhookJob.perform_later(quote.id) unless quote.events.exists?(event: 'account_webhook_sent')
    end
  end

  private

  attr_reader :quote
end
