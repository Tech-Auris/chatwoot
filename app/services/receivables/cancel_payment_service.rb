# Refunds (estorna) a payment: it is canceled with the reason and who did it, never deleted, and
# the installment and the invoice go back to what is still paid.
class Receivables::CancelPaymentService
  pattr_initialize [:payment!, { reason: nil, user: nil }]

  def perform
    raise ClinicInvoice::InvalidOperation, I18n.t('errors.clinic_invoices.cancel_reason_required') if reason.blank?
    raise ClinicInvoice::InvalidOperation, I18n.t('errors.clinic_invoices.payment_canceled') if payment.canceled?

    payment.clinic_installment.with_lock do
      payment.update!(canceled_at: Time.current, canceled_by: user, cancel_reason: reason)
      payment.clinic_installment.clinic_invoice.recalculate!
    end
    payment
  end
end
