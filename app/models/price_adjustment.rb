# A raise of a monthly plan, scheduled on Super Admin → Financeiro → Reajuste
# do mensal. The customers are told NOTICE_DAYS before `effective_on` and the
# new amount reaches their Stripe subscription on it (Billing::PriceAdjustmentJob).
class PriceAdjustment < ApplicationRecord
  NOTICE_DAYS = 30
  TIMEZONE = 'America/Sao_Paulo'.freeze

  belongs_to :created_by, class_name: 'User', optional: true
  has_many :items, class_name: 'PriceAdjustmentItem', dependent: :destroy

  enum :status, { scheduled: 0, notified: 1, applied: 2, cancelled: 3 }, prefix: true

  validates :stripe_product_id, :effective_on, presence: true
  validates :old_unit_amount, :new_unit_amount, numericality: { greater_than: 0 }
  validate :effective_on_after_notice, on: :create

  before_validation { self.notify_on = effective_on - NOTICE_DAYS if effective_on }

  def self.today
    Time.find_zone(TIMEZONE).today
  end

  def self.earliest_effective_on
    today + NOTICE_DAYS
  end

  # The first invoice of a subscription billed on `billing_day` that already
  # carries the new amount, which is the month the customer is told about.
  def first_invoice_on(billing_day)
    [effective_on, effective_on.next_month].map { |month| month.change(day: [billing_day, month.end_of_month.day].min) }
                                           .find { |date| date >= effective_on }
  end

  private

  def effective_on_after_notice
    return if effective_on.blank? || effective_on >= self.class.earliest_effective_on

    errors.add(:effective_on, "precisa ser a partir de #{I18n.l(self.class.earliest_effective_on, format: '%d/%m/%Y')}")
  end
end
