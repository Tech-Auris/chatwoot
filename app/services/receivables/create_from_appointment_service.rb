# Contas a receber of an attended native appointment (Agenda, Padrão plan), called when it is
# marked "Atendido":
#   - the private procedures become an invoice of the patient with one installment due on the day,
#     for the expected price of the booking (`amount_cents`);
#   - each insurance procedure becomes an item of its insurer's invoice of that month (one per
#     insurer and month), due after the insurer's payment term.
# A procedure already in an active invoice is skipped, so attending twice never charges twice.
class Receivables::CreateFromAppointmentService
  DEFAULT_PAYMENT_TERM_DAYS = 30

  pattr_initialize [:appointment!, { user: nil }]

  def perform
    return if appointment.clinic_unit.blank?

    procedures = billable_procedures
    create_private_invoice(procedures.select { |procedure| procedure.payer_kind == 'particular' })
    procedures.select { |procedure| procedure.payer_kind == 'insurance' }.group_by(&:clinic_insurer).each do |insurer, items|
      add_to_insurer_invoice(insurer, items)
    end
  end

  private

  def billable_procedures
    billed = ClinicInvoiceItem.joins(:clinic_invoice).merge(ClinicInvoice.active).select(:appointment_procedure_id)
    appointment.procedures.includes(:clinic_insurer).where.not(id: billed).where('amount_cents > 0').order(:id).to_a
  end

  def attended_on
    (appointment.attended_at || Time.current).to_date
  end

  def create_private_invoice(procedures)
    return if procedures.empty?

    invoice = appointment.account.clinic_invoices.new(clinic_unit: appointment.clinic_unit, payer_kind: :patient, patient: patient,
                                                      source: appointment, created_by: user)
    procedures.each { |procedure| invoice.items.build(item_attributes(procedure)) }
    invoice.total_cents = invoice.items.sum(&:amount_cents)
    invoice.installments.build(number: 1, due_on: attended_on, amount_cents: invoice.total_cents)
    invoice.save!
  end

  # The insurer's row lock serializes two attendances adding to the same monthly invoice.
  def add_to_insurer_invoice(insurer, procedures)
    insurer.lock!
    invoice = monthly_invoice(insurer)
    procedures.each { |procedure| invoice.items.create!(item_attributes(procedure)) }
    total = invoice.items.sum(:amount_cents)
    invoice.update!(total_cents: total)
    invoice.installments.first.update!(amount_cents: total)
    invoice.recalculate!
  end

  def monthly_invoice(insurer)
    competence = attended_on.beginning_of_month
    insurer_invoices = appointment.account.clinic_invoices.active.where(clinic_insurer: insurer, competence_month: competence)
    insurer_invoices.first || begin
      invoice = insurer_invoices.new(clinic_unit: insurer.clinic_unit, payer_kind: :insurer, created_by: user)
      due_on = competence.end_of_month + (insurer.payment_term_days || DEFAULT_PAYMENT_TERM_DAYS).days
      invoice.installments.build(number: 1, due_on: due_on, amount_cents: 0)
      invoice.save!
      invoice
    end
  end

  def item_attributes(procedure)
    { appointment_procedure: procedure, description: procedure.procedure_name.presence || procedure.clinic_procedure&.name || '-',
      amount_cents: procedure.amount_cents }
  end

  # The contact's patient; a contact attended without one gets it, with the contact's name.
  def patient
    contact = appointment.contact
    contact.patient || appointment.account.patients.create!(full_name: contact.name.presence || contact.phone_number, contact: contact)
  end
end
