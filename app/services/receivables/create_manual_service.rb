# "+ Nova cobrança": an invoice typed by hand (a product sale, a one-off charge) for a patient or
# an insurer of the unit, split in monthly installments from the first due date. The leftover
# cents of the split go to the last installment, so the installments always add up to the total.
class Receivables::CreateManualService
  pattr_initialize [:account!, :params!, { user: nil }]

  def self.split(total_cents, count)
    base = total_cents / count
    Array.new(count) { |index| index == count - 1 ? total_cents - (base * (count - 1)) : base }
  end

  def perform
    invoice = account.clinic_invoices.new(clinic_unit: clinic_unit, payer_kind: params[:payer_kind], description: params[:description],
                                          patient: patient, clinic_insurer: insurer, total_cents: total_cents, created_by: user)
    invoice.items.build(description: params[:description].presence || '-', amount_cents: total_cents)
    build_installments(invoice)
    invoice.save!
    invoice
  end

  private

  def build_installments(invoice)
    first_due = params[:first_due_on].present? ? Date.parse(params[:first_due_on].to_s) : Date.current
    self.class.split(total_cents, installments_count).each_with_index do |amount, index|
      invoice.installments.build(number: index + 1, due_on: first_due + index.months, amount_cents: amount)
    end
  end

  def clinic_unit
    @clinic_unit ||= account.clinic_units.find(params[:clinic_unit_id])
  end

  def patient
    account.patients.find(params[:patient_id]) if params[:payer_kind] == 'patient' && params[:patient_id].present?
  end

  def insurer
    clinic_unit.insurers.find(params[:clinic_insurer_id]) if params[:payer_kind] == 'insurer' && params[:clinic_insurer_id].present?
  end

  def total_cents
    params[:total_cents].to_i.tap do |total|
      raise ClinicInvoice::InvalidOperation, I18n.t('errors.clinic_invoices.amount_invalid') unless total.positive?
    end
  end

  def installments_count
    params[:installments_count].to_i.clamp(1, Quote::MAX_INSTALLMENTS)
  end
end
