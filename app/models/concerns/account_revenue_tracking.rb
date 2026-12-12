# "Quero calcular Faturamento e ROAS" (Configurações → Marketing → Pixel e
# Dados). With it on, the funnel, the reports and the conversion events use
# the value of each appointment: the expected value when it is booked and the
# realized value when the patient attends (see Funnel::CardValue).
module AccountRevenueTracking
  extend ActiveSupport::Concern

  included do
    store_accessor :settings, :revenue_tracking_enabled, :revenue_estimate_enabled, :ask_expected_amount, :ask_realized_amount
    validate :average_ticket_required_for_revenue_tracking
  end

  def revenue_tracking?
    ActiveModel::Type::Boolean.new.cast(revenue_tracking_enabled) == true
  end

  # "Valor estimado": quantity × average ticket in the stages before the booking.
  def revenue_estimate?
    revenue_tracking? && ActiveModel::Type::Boolean.new.cast(revenue_estimate_enabled) == true
  end

  def average_ticket_cents
    (average_ticket.to_f * 100).round
  end

  private

  def average_ticket_required_for_revenue_tracking
    return unless revenue_tracking?
    return if average_ticket.to_f.positive?

    errors.add(:average_ticket, I18n.t('errors.account.average_ticket_required'))
  end
end
