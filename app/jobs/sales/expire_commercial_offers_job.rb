# A commercial offer (CommercialOffer) not paid by the end of its link expires:
# the PIX cob has already expired with it, and the AsaaS charge is taken down
# so a late card payment has nowhere to land. Nothing changes on the account.
class Sales::ExpireCommercialOffersJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    CommercialOffer.expirable.find_each do |offer|
      Billing::ManualPayment.remove_asaas!(offer) if offer.asaas_installment_id.present?
      offer.update!(status: :expired)
      offer.account.billing_events.create!(event: 'offer_expired', metadata: { commercial_offer_id: offer.id })
    end
  end
end
