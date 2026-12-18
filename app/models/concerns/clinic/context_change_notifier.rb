# Tells n8n that the clinic context of the account changed (`clinic_context.updated`), so it rewrites
# the secretary's cache of that clinic instead of waiting for the hourly refresh. Included with one
# line in each model of the clinic base layer. Debounced per account: the first change opens a
# DEBOUNCE window and one webhook goes out when it ends, carrying every change made in it.
module Clinic::ContextChangeNotifier
  extend ActiveSupport::Concern

  DEBOUNCE = 10.seconds
  DEBOUNCE_KEY = 'CLINIC_CONTEXT_UPDATED::%<account_id>d'.freeze
  # Where a model without account_id finds it, in this order.
  PARENTS = %i[clinic_unit clinic_insurer professional_unit professional].freeze

  included do
    after_commit :notify_clinic_context_change
  end

  def clinic_context_account_id
    return account_id if has_attribute?(:account_id)

    parent = PARENTS.lazy.filter_map { |name| public_send(name) if self.class.reflect_on_association(name) }.first
    parent&.clinic_context_account_id
  end

  private

  def notify_clinic_context_change
    account_id = clinic_context_account_id
    return if account_id.nil?
    return unless Redis::Alfred.set(format(DEBOUNCE_KEY, account_id: account_id), 1, nx: true, ex: DEBOUNCE.to_i)

    Clinic::ContextUpdatedJob.set(wait: DEBOUNCE).perform_later(account_id)
  end
end
