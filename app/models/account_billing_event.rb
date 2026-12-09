# The history of the delinquency ladder (Billing::DelinquencyLadder) on an
# account: each step it took, with the date, as proof in a later collection.
# It lives on the account rather than on the proposal because a customer
# billed without one is going to follow the same ladder.
class AccountBillingEvent < ApplicationRecord
  NOTICE_KINDS = %w[failed reminder last_day suspended paid].freeze
  EVENTS = (%w[payment_failed ai_disabled_by_billing account_suspended account_reactivated
               billing_manual_override suspended_messages_purged] +
            NOTICE_KINDS.flat_map { |kind| ["billing_notice_#{kind}_sent", "billing_notice_#{kind}_failed"] }).freeze

  belongs_to :account
  belongs_to :sales_quote, optional: true

  validates :event, inclusion: { in: EVENTS }
end
