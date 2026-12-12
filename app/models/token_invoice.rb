# == Schema Information
#
# Table name: token_invoices
#
#  id                  :bigint           not null, primary key
#  ai_off_at           :datetime
#  amount              :integer          default(0), not null
#  boleto_url          :string
#  charge_attempted_at :datetime
#  due_on              :date             not null
#  hosted_invoice_url  :string
#  issued_notice_at    :datetime
#  items               :jsonb            not null
#  overdue_notice_at   :datetime
#  paid_at             :datetime
#  period              :string           not null
#  status              :integer          default("open"), not null
#  created_at          :datetime         not null
#  updated_at          :datetime         not null
#  account_id          :bigint           not null
#  asaas_payment_id    :string
#  stripe_invoice_id   :string           not null
#
# Indexes
#
#  index_token_invoices_on_account_id         (account_id)
#  index_token_invoices_on_asaas_payment_id   (asaas_payment_id) WHERE (asaas_payment_id IS NOT NULL)
#  index_token_invoices_on_status             (status)
#  index_token_invoices_on_stripe_invoice_id  (stripe_invoice_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id)
#

# A postpaid token invoice (Financial::TokenBillingService), followed day by
# day by Billing::TokenInvoiceLadder: charged on the card on the due date,
# a warning the day after, and the AI turned off AI_OFF_AFTER_DAYS after the
# due date when still unpaid. `items` is the usage report of the invoice: one
# line per category (`category`, `quantity`, `amount` in cents).
class TokenInvoice < ApplicationRecord
  # Issued up to day 4, it is due on day 5 of the month; later, 4 days after.
  DUE_DAY = 5
  LATE_ISSUE_DAYS_UNTIL_DUE = 4
  # Day 6: the payment is missing. Day 11: the AI is turned off (5 full days
  # of warning, 6 to 10).
  OVERDUE_AFTER_DAYS = 1
  AI_OFF_AFTER_DAYS = 6

  belongs_to :account

  enum :status, { open: 0, paid: 1, void: 2 }, prefix: true

  validates :stripe_invoice_id, presence: true, uniqueness: true
  validates :period, :due_on, presence: true

  def self.due_on_for(issued_on)
    return issued_on.change(day: DUE_DAY) if issued_on.day < DUE_DAY

    issued_on + LATE_ISSUE_DAYS_UNTIL_DUE.days
  end

  def overdue_on
    due_on + OVERDUE_AFTER_DAYS.days
  end

  def ai_off_on
    due_on + AI_OFF_AFTER_DAYS.days
  end
end
