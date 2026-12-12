# Tells the deal's ClickUp task that the customer renewed. A ClickUp hiccup
# never blocks the renewal: it is logged and dropped.
class Billing::RenewalClickupCommentJob < ApplicationJob
  queue_as :low

  PAYMENT_LABELS = Sales::ContractClickupComment::PAYMENT_LABELS

  def perform(renewal_id)
    renewal = LicenseRenewal.find(renewal_id)
    task_id = renewal.sales_quote&.clickup_task_id
    client = Integrations::Clickup::Client.new
    return if task_id.blank? || !client.configured?

    client.add_comment(task_id, comment(renewal))
  rescue Integrations::Clickup::Client::Error => e
    Rails.logger.warn("[renewal] clickup comment not posted: #{e.message}")
  end

  private

  def comment(renewal)
    amount = Billing::RenewalPricing.new(renewal).charge_for(renewal.payment_method || 'pix')
    ["🔁 *Licença renovada* (vencimento #{renewal.due_on.strftime('%d/%m/%Y')})",
     "*Forma de pagamento:* #{PAYMENT_LABELS.fetch(renewal.payment_method.to_s, renewal.paid_via)}",
     "*Valor:* #{Sales::ReservationMessageBuilder.format_money(amount)}"].join("\n")
  end
end
