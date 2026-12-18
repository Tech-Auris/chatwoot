# Creates a commercial offer (CommercialOffer) from the Super Admin screen:
# prices it on the server (Sales::CommercialOfferPricing), freezes the result
# and the link's validity, and records on the account's billing history the
# offer and every adjustment — who gave it, on which item, from how much to how
# much and why.
class Sales::CreateCommercialOfferService
  DEFAULT_VALIDITY_DAYS = 7

  def initialize(account:, created_by:, validity_days: nil, **lines)
    @account = account
    @created_by = created_by
    @validity_days = validity_days.to_i
    @lines = lines
  end

  def perform
    pricing = Sales::CommercialOfferPricing.new(account: account, by: created_by&.name, **lines).perform
    CommercialOffer.transaction do
      offer = account.commercial_offers.create!(
        created_by: created_by, status: :sent, expires_at: expires_at(pricing),
        items: pricing[:items], blocks: pricing[:blocks], amount: pricing[:amount], pix_amount: pricing[:pix_amount],
        max_installments: pricing[:max_installments]
      )
      record(offer)
      offer
    end
  end

  private

  attr_reader :account, :created_by, :lines

  # A monthly customer's renewal must be paid before the next charge of the
  # month, the date its Stripe subscription is set to end on.
  def expires_at(pricing)
    renewal = pricing[:blocks]['renewal']
    expires_at = validity.days.from_now
    return expires_at unless renewal && account.account_subscription.billing_cycle_monthly?

    [expires_at, Date.parse(renewal[:due_on]).in_time_zone(Billing::DelinquencyLadder::TIME_ZONE).beginning_of_day].min
  end

  def validity
    CommercialOffer::VALIDITY_DAYS.include?(@validity_days) ? @validity_days : DEFAULT_VALIDITY_DAYS
  end

  def record(offer)
    account.billing_events.create!(event: 'offer_created', metadata: { commercial_offer_id: offer.id, amount: offer.amount,
                                                                       pix_amount: offer.pix_amount, by: created_by&.name })
    offer.items.select { |item| item['adjustment'].present? }.each do |item|
      account.billing_events.create!(event: 'offer_adjustment', metadata: {
                                       commercial_offer_id: offer.id, item: item['name'], kind: item.dig('adjustment', 'kind'),
                                       value: item.dig('adjustment', 'value'), list_amount: item['list_amount'], amount: item['amount'],
                                       reason: item.dig('adjustment', 'reason'), by: created_by&.name
                                     })
    end
  end
end
