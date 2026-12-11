# A Stripe price by tiers, the way Stripe bills it (and the way the proposal
# cart prices it in the Super Admin):
#
#   * `graduated`: each band is charged at its own price — the first 8
#     professionals at R$ 59, the next 21 at R$ 29, and so on;
#   * `volume`: the whole quantity is charged at the band it falls in.
#
# `tiers`: [{ up_to:, unit_amount:, flat_amount: }] in cents, the last band
# with `up_to: nil`.
module Billing::TieredPrice
  module_function

  def total(tiers:, mode:, quantity:)
    return 0 unless quantity.positive?
    return volume_total(tiers, quantity) if mode.to_s == 'volume'

    graduated_total(tiers, quantity)
  end

  # What each of `quantity` more units costs for a customer who already holds
  # `held`: the difference the new units make to the line, spread over them.
  def unit_amount(tiers:, mode:, held:, quantity:)
    added = total(tiers: tiers, mode: mode, quantity: held + quantity) - total(tiers: tiers, mode: mode, quantity: held)
    (added.to_r / quantity).round
  end

  def volume_total(tiers, quantity)
    tier = tiers.find { |candidate| candidate[:up_to].nil? || quantity <= candidate[:up_to] } || tiers.last
    (quantity * tier[:unit_amount].to_i) + tier[:flat_amount].to_i
  end

  def graduated_total(tiers, quantity)
    previous_cap = 0
    tiers.sum do |tier|
      cap = tier[:up_to] || Float::INFINITY
      take = [cap, quantity].min - previous_cap
      previous_cap = cap
      take.positive? ? (take * tier[:unit_amount].to_i) + tier[:flat_amount].to_i : 0
    end
  end
end
