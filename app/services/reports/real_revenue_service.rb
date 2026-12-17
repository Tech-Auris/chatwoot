# Revenue actually received per conversation in a period (cash basis), for the campaign ROI:
#   - Prontuário Auris (Padrão plan, `erp_enabled`): the payments of the Financeiro whose payment
#     date falls in the period, through the invoice's source (the appointment or the proposal of the
#     conversation). An insurer's monthly invoice has no source: its payment is split among its items
#     by amount, each share going to the conversation of the item's appointment.
#   - Otherwise: the `amount_paid` the clinic's external ERP sent for the procedures of the
#     appointments attended in the period.
# A refunded payment does not count. Conversations without revenue are left out.
class Reports::RealRevenueService
  pattr_initialize [:account!, { range: nil }]

  def by_conversation
    totals = account.erp_enabled? ? from_payments : from_amount_paid
    totals.select { |_conversation_id, cents| cents.to_i.positive? }
  end

  private

  def from_payments
    paid = paid_by_invoice
    return {} if paid.empty?

    by_source = conversation_by_source(paid.keys)
    shares = item_shares(paid.keys - by_source.keys)
    paid.each_with_object(Hash.new(0)) do |(invoice_id, cents), totals|
      next totals[by_source[invoice_id]] += cents if by_source.key?(invoice_id)

      shares.fetch(invoice_id, {}).each { |conversation_id, weight| totals[conversation_id] += (cents * weight).round }
    end
  end

  def paid_by_invoice
    scope = ClinicPayment.active.where(account_id: account.id)
    scope = scope.where(paid_on: range.first.to_date..range.last.to_date) if range.present?
    scope.joins(:clinic_installment).group('clinic_installments.clinic_invoice_id').sum(:amount_cents)
  end

  # invoice id => conversation of the appointment or proposal it was born from.
  def conversation_by_source(invoice_ids)
    invoices = ClinicInvoice.where(id: invoice_ids)
    { 'Appointment' => 'appointments', 'Quote' => 'quotes' }.flat_map do |source_type, table|
      invoices.where(source_type: source_type)
              .joins("INNER JOIN #{table} ON #{table}.id = clinic_invoices.source_id")
              .where.not(table => { conversation_id: nil })
              .pluck(:id, "#{table}.conversation_id")
    end.to_h
  end

  # invoice id => { conversation id => share of the invoice }, by the amount of each item.
  def item_shares(invoice_ids)
    rows = ClinicInvoiceItem.where(clinic_invoice_id: invoice_ids).where('clinic_invoice_items.amount_cents > 0')
                            .left_joins(appointment_procedure: :appointment)
                            .pluck(:clinic_invoice_id, 'appointments.conversation_id', :amount_cents)
    rows.group_by(&:first).transform_values { |items| shares_of(items) }
  end

  # [[invoice id, conversation id, amount], …] of one invoice → { conversation id => share }.
  def shares_of(items)
    total = items.sum(&:third).to_f
    items.select(&:second).group_by(&:second).transform_values { |list| list.sum(&:third) / total }
  end

  def from_amount_paid
    scope = AppointmentProcedure.joins(:appointment).merge(Appointment.attended)
                                .where(appointments: { account_id: account.id })
                                .where.not(appointments: { conversation_id: nil })
    scope = scope.where('COALESCE(appointments.attended_at, appointments.scheduled_for) BETWEEN ? AND ?', range.first, range.last) if range.present?
    scope.group('appointments.conversation_id').sum(:amount_paid_cents)
  end
end
