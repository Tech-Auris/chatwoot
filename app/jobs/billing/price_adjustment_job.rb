# Runs the scheduled raises of the monthly plan, every day at 07:00 São Paulo:
#   * on `notify_on` (30 days ahead) each customer gets the e-mail with their
#     own new amount;
#   * on `effective_on` the plan line of each subscription told about it moves
#     to the new amount in Stripe, from the next invoice on.
# Both steps are per item and idempotent (`emailed_at`, `status`), so running
# again after a failure only picks up what is left. A customer that fails does
# not hold the others back: the item keeps the error for the screen.
class Billing::PriceAdjustmentJob < ApplicationJob
  queue_as :low

  ENDED_STATUSES = %w[canceled incomplete_expired].freeze

  def perform
    today = PriceAdjustment.today
    PriceAdjustment.status_scheduled.where(notify_on: ..today).find_each { |adjustment| notify(adjustment) }
    PriceAdjustment.status_notified.where(effective_on: ..today).find_each { |adjustment| apply(adjustment) }
  end

  private

  def notify(adjustment)
    adjustment.items.status_pending.where(emailed_at: nil).includes(:account).find_each { |item| email(item) }
    adjustment.update!(status: :notified, notified_at: Time.current)
  end

  def email(item)
    recipients = Billing::Recipients.for(item.account)
    return item.update!(status: :failed, error: 'Conta sem e-mail para avisar') if recipients.empty?

    BillingMailer.with(account: item.account).price_adjustment(item, recipients).deliver_now
    item.update!(status: :notified, emailed_at: Time.current, recipients: recipients, error: nil)
  rescue StandardError => e
    item.update!(status: :failed, error: e.message.truncate(250))
  end

  def apply(adjustment)
    adjustment.items.status_notified.find_each { |item| apply_item(item) }
    adjustment.update!(status: :applied, applied_at: Time.current)
  end

  def apply_item(item)
    subscription = client.retrieve_subscription(item.stripe_subscription_id)
    return item.update!(status: :skipped, error: 'Assinatura cancelada antes da data') if ENDED_STATUSES.include?(subscription.status)

    line = subscription.items.data.find { |candidate| candidate.id == item.stripe_subscription_item_id }
    return item.update!(status: :failed, error: 'Linha do plano não existe mais na assinatura') if line.nil?

    client.update_subscription_item(line, unit_amount: item.new_amount)
    item.update!(status: :applied, applied_at: Time.current, error: nil)
  rescue Integrations::Stripe::Client::Error => e
    item.update!(status: :failed, error: e.message.truncate(250))
  end

  def client
    @client ||= Integrations::Stripe::Client.new
  end
end
