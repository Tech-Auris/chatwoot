# Prices a clinic proposal (Quote): what the items add up to, the discount (a percentage of the
# subtotal or a fixed R$ amount, never more than the subtotal), the total and the installments.
# Installments split the total in whole cents; the cents left over go to the first one, so the
# installments always add up to the total.
class Quotes::CalculatorService
  Result = Struct.new(:subtotal_cents, :discount_cents, :total_cents, :installments, keyword_init: true)

  def initialize(items:, discount_kind: 'amount', discount_percent: nil, discount_cents: 0, installments_count: 1)
    @items = items
    @discount_kind = discount_kind
    @discount_percent = discount_percent
    @discount_cents = discount_cents
    @installments_count = [installments_count.to_i, 1].max
  end

  def perform
    subtotal = @items.sum { |item| item[:quantity].to_i * item[:unit_amount_cents].to_i }
    discount = [discount_for(subtotal), subtotal].min
    total = subtotal - discount
    Result.new(subtotal_cents: subtotal, discount_cents: discount, total_cents: total, installments: installments_for(total))
  end

  private

  def discount_for(subtotal)
    return (subtotal * @discount_percent.to_d / 100).round.to_i if @discount_kind == 'percent'

    [@discount_cents.to_i, 0].max
  end

  def installments_for(total)
    base, remainder = total.divmod(@installments_count)
    Array.new(@installments_count) { |index| index.zero? ? base + remainder : base }
  end
end
