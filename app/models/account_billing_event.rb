# The history of the delinquency ladder (Billing::DelinquencyLadder) on an
# account: each step it took, with the date, as proof in a later collection.
# It lives on the account rather than on the proposal because a customer
# billed without one is going to follow the same ladder. The token invoices
# write their steps here too.
class AccountBillingEvent < ApplicationRecord
  # The token notices (Billing::TokenNoticeService).
  TOKEN_NOTICE_KINDS = %w[token_issued token_overdue token_ai_disabled token_paid
                          token_payment_missing token_payment_missing_ai_disabled].freeze
  NOTICE_KINDS = (%w[failed warning ai_disabled reminder last_day suspended paid] + TOKEN_NOTICE_KINDS).freeze
  # The card an older monthly customer registers from an overdue notice
  # (Billing::LegacySubscriptionCard).
  LEGACY_CARD_EVENTS = %w[legacy_card_saved legacy_card_charged].freeze
  # The postpaid token invoices (Billing::TokenInvoiceLadder) and the payment
  # method they are charged on (Billing::TokenPaymentMethod).
  TOKEN_EVENTS = %w[token_invoice_issued token_boleto_failed token_charge_attempted token_charge_failed token_invoice_voided
                    token_payment_received token_card_saved token_boleto_enabled token_boleto_disabled
                    token_payment_missing_started ai_restored_by_billing].freeze
  # The license renewal (LicenseRenewal): notices before the due date, the
  # reminder of a recurring card, the confirmation and the Super Admin actions.
  RENEWAL_NOTICE_KINDS = %w[renewal_15 renewal_5 renewal_1 renewal_card_recurring renewal_paid].freeze
  RENEWAL_EVENTS = %w[renewal_subscription_registered renewal_paid renewal_option_enabled renewal_amount_adjusted renewal_cancelled].freeze
  # The commercial offers to existing customers (CommercialOffer): each
  # discount, courtesy or free amount is kept with who gave it and why.
  OFFER_EVENTS = %w[offer_created offer_adjustment offer_paid offer_expired renewal_cycle_changed].freeze
  EVENTS = (%w[payment_failed ai_disabled_by_billing account_suspended account_reactivated
               billing_manual_override suspended_messages_purged] + TOKEN_EVENTS + RENEWAL_EVENTS + OFFER_EVENTS +
            LEGACY_CARD_EVENTS +
            (NOTICE_KINDS + RENEWAL_NOTICE_KINDS).flat_map { |kind| ["billing_notice_#{kind}_sent", "billing_notice_#{kind}_failed"] }).freeze

  belongs_to :account
  belongs_to :sales_quote, optional: true

  validates :event, inclusion: { in: EVENTS }
end
