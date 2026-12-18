# Registers a payment received on an installment (by hand, no gateway). A partial payment leaves
# the installment "Parcial" until it is paid; more than what is left is refused.
class Receivables::RegisterPaymentService
  pattr_initialize [:installment!, :params!, { user: nil }]

  def perform
    installment.with_lock do
      validate!
      payment = installment.payments.create!(account_id: invoice.account_id, amount_cents: params[:amount_cents].to_i,
                                             payment_method: params[:payment_method], card_brand: card_brand,
                                             paid_on: params[:paid_on].presence || Date.current, notes: params[:notes],
                                             received_by: user)
      invoice.recalculate!
      payment
    end
  end

  private

  def invoice
    installment.clinic_invoice
  end

  def card_brand
    params[:card_brand].presence if ClinicPayment::CARD_METHODS.include?(params[:payment_method])
  end

  def validate!
    raise ClinicInvoice::InvalidOperation, I18n.t('errors.clinic_invoices.canceled') if installment.canceled? || invoice.canceled?
    raise ClinicInvoice::InvalidOperation, I18n.t('errors.clinic_invoices.amount_invalid') unless params[:amount_cents].to_i.positive?
    return if params[:amount_cents].to_i <= installment.remaining_cents

    raise ClinicInvoice::InvalidOperation, I18n.t('errors.clinic_invoices.amount_above_remaining')
  end
end
