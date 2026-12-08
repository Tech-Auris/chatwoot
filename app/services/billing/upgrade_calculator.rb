# The arithmetic of an upgrade, with no I/O (decisions of 30/11/2026):
#
# Recurring add-ons are paid from today to the renewal:
#   * months remaining: rounded to the nearest month, at least 1;
#   * amount: the monthly price of the customer's cycle (the cycle price from
#     Stripe divided by its months — the annual one already carries its 10%)
#     times the months remaining;
#   * PIX à vista: a discount proportional to the time left (annual 10% ×
#     months ÷ 12, semiannual 5% × months ÷ 6);
#   * card: interest-free, up to the months remaining.
#
# One-off services: PIX at list price, or card with an instalment of at least
# R$ 500 and at most 12 of them.
module Billing::UpgradeCalculator
  module_function

  MIN_ONE_OFF_INSTALLMENT = 50_000
  MAX_ONE_OFF_INSTALLMENTS = 12

  def months_remaining(from:, to:)
    whole = ((to.year * 12) + to.month) - ((from.year * 12) + from.month)
    whole -= 1 if from + whole.months > to
    anchor = from + whole.months
    fraction = (to - anchor).to_f / ((anchor + 1.month) - anchor)
    [whole + (fraction >= 0.5 ? 1 : 0), 1].max
  end

  # `lines`: [{ unit_amount:, quantity: }], `unit_amount` being the price for
  # the whole cycle in cents.
  def recurring(lines:, billing_cycle:, months:)
    cycle_months = AccountSubscription::CYCLE_MONTHS.fetch(billing_cycle.to_s)
    amount = lines.sum { |line| Rational(line[:unit_amount] * line[:quantity], cycle_months) * months }.round
    full_percent = Sales::CheckoutService.pix_discount_for(billing_cycle)
    percent = Rational(full_percent * months, cycle_months)

    { kind: 'recurring', months_remaining: months, amount: amount,
      pix_discount_percent: percent.to_f.round(2), pix_amount: amount - (amount * percent / 100).round,
      max_installments: months }
  end

  def one_off(lines:)
    amount = lines.sum { |line| line[:unit_amount] * line[:quantity] }

    { kind: 'one_off', months_remaining: nil, amount: amount, pix_discount_percent: 0.0, pix_amount: amount,
      max_installments: (amount / MIN_ONE_OFF_INSTALLMENT).clamp(1, MAX_ONE_OFF_INSTALLMENTS) }
  end
end
