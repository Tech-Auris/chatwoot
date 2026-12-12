# One customer of a PriceAdjustment: the plan line of their subscription, what
# it costs today and what it costs from the adjustment date. `excluded` is a
# customer the team chose to leave out; `skipped` one whose subscription ended
# before the date.
class PriceAdjustmentItem < ApplicationRecord
  belongs_to :price_adjustment
  belongs_to :account

  enum :status, { pending: 0, notified: 1, applied: 2, skipped: 3, failed: 4, excluded: 5 }, prefix: true

  validates :stripe_subscription_id, :old_amount, presence: true
  validates :new_amount, presence: true, unless: :status_excluded?

  # What the customer is billed for the line, quantity included.
  def old_total
    old_amount * quantity
  end

  def new_total
    new_amount * quantity
  end
end
