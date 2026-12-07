# An upgrade left unpaid for UpgradeOrder::EXPIRATION is cancelled: the PIX
# cob has already expired with it, and the AsaaS charge is taken down so a
# late card payment has nowhere to land.
class Billing::ExpireUpgradeOrdersJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    UpgradeOrder.expired.find_each do |order|
      remove_asaas_charge(order) if order.asaas_installment_id.present?
      order.update!(status: :cancelled)
    end
  end

  private

  def remove_asaas_charge(order)
    asaas = Integrations::Asaas::Client.new
    order.installments == 1 ? asaas.delete_payment(order.asaas_installment_id) : asaas.delete_installment(order.asaas_installment_id)
  rescue Integrations::Asaas::Client::Error => e
    Rails.logger.info("[upgrade] asaas charge #{order.asaas_installment_id} not removed: #{e.message}")
  end
end
