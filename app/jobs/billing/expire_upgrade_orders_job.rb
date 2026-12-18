# An upgrade left unpaid for UpgradeOrder::EXPIRATION is cancelled: the PIX
# cob has already expired with it, and the AsaaS charge is taken down so a
# late card payment has nowhere to land.
class Billing::ExpireUpgradeOrdersJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    UpgradeOrder.expired.find_each do |order|
      Billing::ManualPayment.remove_asaas!(order) if order.asaas_installment_id.present?
      order.update!(status: :cancelled)
    end
  end
end
