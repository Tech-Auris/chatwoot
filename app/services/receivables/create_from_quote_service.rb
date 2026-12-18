# The patient's invoice of an approved proposal (Quotes::ApproveService): its items (and the
# discount as a negative line) and the monthly installments the patient approved. Nothing happens
# when the proposal already has an active invoice.
class Receivables::CreateFromQuoteService
  pattr_initialize [:quote!, :installments!, { user: nil }]

  def perform
    return if ClinicInvoice.active.exists?(source: quote)

    invoice = quote.account.clinic_invoices.new(clinic_unit: quote.clinic_unit, payer_kind: :patient, patient: quote.patient,
                                                source: quote, total_cents: quote.total_cents, created_by: user,
                                                description: quote.display_number)
    build_items(invoice)
    build_installments(invoice)
    invoice.save!
    invoice
  end

  private

  def build_installments(invoice)
    installments.each do |installment|
      invoice.installments.build(installment.to_h.symbolize_keys.slice(:number, :due_on, :amount_cents))
    end
  end

  def build_items(invoice)
    quote.items.each do |item|
      description = item.quantity > 1 ? "#{item.name} (#{item.quantity}x)" : item.name
      invoice.items.build(description: description, amount_cents: item.total_cents)
    end
    return unless quote.discount_cents.positive?

    invoice.items.build(description: I18n.t('receivables.discount'), amount_cents: -quote.discount_cents)
  end
end
