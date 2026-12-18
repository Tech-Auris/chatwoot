# The card registered from an overdue notice was saved in Stripe: the
# subscription moves to it and the open invoice is charged
# (Billing::LegacySubscriptionCard).
class Billing::LegacySubscriptionCardJob < ApplicationJob
  queue_as :default
  retry_on Integrations::Stripe::Client::ProviderUnavailable, wait: :polynomially_longer, attempts: 5

  def perform(account_id, subscription_id, setup_intent_id)
    Billing::LegacySubscriptionCard.new(account: Account.find(account_id)).save!(subscription_id: subscription_id, setup_intent_id: setup_intent_id)
  end
end
