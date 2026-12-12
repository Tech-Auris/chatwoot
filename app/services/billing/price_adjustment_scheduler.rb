# Schedules a raise of a monthly plan from what the team confirmed on the
# preview. The preview is computed again here instead of trusting the browser;
# only what the team decided by hand comes from it, keyed by subscription:
#   * `excluded: true` — "não reajustar este cliente", recorded as excluded;
#   * `new_amount` (+ `stripe_subscription_item_id`) — the value typed on a row
#     marked for review, which can't be scheduled without one.
# A subscription started after this moment is not part of the raise: its
# customer was never told.
class Billing::PriceAdjustmentScheduler
  class Invalid < StandardError; end

  pattr_initialize [:attributes!, :overrides!, :user!, :client]

  def perform
    adjustment = PriceAdjustment.new(attributes.merge(created_by: user))
    raise Invalid, adjustment.errors.map(&:message).to_sentence unless adjustment.valid?

    adjustment.items.build(preview_rows.map { |row| item_attributes(row).merge(first_invoice_on: adjustment.first_invoice_on(row[:billing_day])) })
    adjustment.save!
    Billing::PriceAdjustmentJob.perform_later if adjustment.notify_on <= PriceAdjustment.today
    adjustment
  end

  private

  def item_attributes(row)
    override = overrides.fetch(row[:stripe_subscription_id], {}).to_h.symbolize_keys
    item = row.slice(:account_id, :stripe_subscription_id, :stripe_subscription_item_id, :quantity, :old_amount, :new_amount)
    return item.merge(status: :excluded, new_amount: nil) if ActiveModel::Type::Boolean.new.cast(override[:excluded])
    return item if row[:state] == 'ok'

    reviewed(item, row, override)
  end

  def reviewed(item, row, override)
    raise Invalid, "Revise o valor de #{row[:account_name]} ou tire o cliente do reajuste." if override[:new_amount].blank?

    line = row[:lines].find { |candidate| candidate[:stripe_subscription_item_id] == override[:stripe_subscription_item_id] }
    item.merge((line || {}).slice(:stripe_subscription_item_id, :quantity, :old_amount), new_amount: override[:new_amount].to_i)
  end

  def preview_rows
    Billing::PriceAdjustmentPreview.new(
      product_id: attributes[:stripe_product_id], old_unit_amount: attributes[:old_unit_amount],
      new_unit_amount: attributes[:new_unit_amount], client: client
    ).rows
  end
end
