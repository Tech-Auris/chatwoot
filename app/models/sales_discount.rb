# A discount the sales team can stack on a proposal, kept in Super Admin →
# Commercial → Descontos so a new one (or a different product) needs no deploy.
#
# It takes either a percent or a fixed amount in cents (`kind`). With no
# products it comes off the whole order; with products it only touches the
# lines sold from those Stripe products (an "isenção" is just 100% on a
# product). Proposals keep their own copy of what was applied
# (`SalesQuote#applied_discounts`), so editing one here never moves a proposal
# that already exists.
class SalesDiscount < ApplicationRecord
  KINDS = %w[percent fixed].freeze

  validates :name, presence: true
  validates :kind, inclusion: { in: KINDS }
  validates :percent, presence: true, numericality: { greater_than: 0, less_than_or_equal_to: 100 }, if: :percent?
  validates :amount_cents, presence: true, numericality: { only_integer: true, greater_than: 0 }, if: :fixed?

  before_validation :clean_product_ids

  scope :ordered, -> { order(:position, :id) }
  scope :active, -> { where(active: true) }

  def fixed?
    kind == 'fixed'
  end

  def percent?
    kind == 'percent'
  end

  def product_scoped?
    stripe_product_ids.any?
  end

  # How the discount reads in the proposal's summary: "10% reunião",
  # "R$ 500 indicação", "isenção implantação". A full waiver is named on its
  # own; a partial one leads with the percent or the amount. Codes and acronyms ("ANUAL597", "API") keep their
  # casing: only a first word with a lowercase letter is lowered.
  def label
    name_part = name[/\A\S+/].match?(/\p{Ll}/) ? name.sub(/\A./, &:downcase) : name
    return "R$ #{format_amount} #{name_part}" if fixed?

    percent.to_d == 100 ? name_part : "#{format_percent}% #{name_part}"
  end

  def snapshot
    { discount_id: id, name: name, label: label, kind: kind, percent: percent.to_f, amount_cents: amount_cents,
      stripe_product_ids: stripe_product_ids, expires_with_reservation: expires_with_reservation }
  end

  private

  def format_percent
    (percent % 1).zero? ? percent.to_i : percent.to_f
  end

  # "R$ 500" for whole reais, "R$ 499,90" otherwise.
  def format_amount
    Sales::ReservationMessageBuilder.format_money(amount_cents).delete_suffix(',00')
  end

  def clean_product_ids
    self.stripe_product_ids = Array(stripe_product_ids).map { |id| id.to_s.strip }.compact_blank.uniq
  end
end
