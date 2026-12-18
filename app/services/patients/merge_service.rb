# Merges two patients of the same person into one (Prontuário Auris). The one with the oldest
# record (lowest record number, else created first) is kept; its empty fields are filled from the
# other, which hands over its insurance cards, its medical record entries, its proposals, its receivables
# and its contact's appointments and is then deleted.
# Both sides land in the audit trail (the update of the kept one and the deletion of the other).
class Patients::MergeService
  FIELDS = (%w[full_name phone_number email cpf birth_date health_insurance patient_id_erp info] + Patient::MEDICAL_RECORD_FIELDS).freeze

  attr_reader :keeper, :absorbed

  def initialize(patient, other)
    @keeper, @absorbed = [patient, other].sort_by { |item| [item.record_number || Float::INFINITY, item.created_at, item.id] }
  end

  def perform
    raise ArgumentError, 'patients of different accounts' if keeper.account_id != absorbed.account_id || keeper == absorbed

    Patient.transaction do
      move_insurances
      move_contact
      move_clinical_records
      move_quotes
      move_invoices
      absorbed.destroy!
      fill_blank_fields
      keeper.record_activity('merge', { 'merged_patient' => ["#{absorbed.display_name} (##{absorbed.id})", nil] })
    end
    keeper
  end

  private

  # The absorbed patient goes first, so the CPF and the contact it holds are free for the kept one.
  def fill_blank_fields
    FIELDS.each { |field| keeper[field] = absorbed[field] if keeper[field].blank? && absorbed[field].present? }
    keeper.save!
  end

  def move_insurances
    taken = keeper.insurances.pluck(:insurer_id, :card_number)
    absorbed.insurances.each do |insurance|
      next if taken.include?([insurance.insurer_id, insurance.card_number])

      insurance.update!(patient: keeper, primary: insurance.primary? && keeper.insurances.none?(&:primary?))
    end
    absorbed.insurances.reload
  end

  # The medical record entries follow the person; finalized entries are read only, hence update_all.
  def move_clinical_records
    absorbed.clinical_records.update_all(patient_id: keeper.id) # rubocop:disable Rails/SkipsModelValidations
    absorbed.clinical_records.reset
  end

  def move_quotes
    absorbed.quotes.update_all(patient_id: keeper.id) # rubocop:disable Rails/SkipsModelValidations
    absorbed.quotes.reset
  end

  def move_invoices
    absorbed.clinic_invoices.update_all(patient_id: keeper.id) # rubocop:disable Rails/SkipsModelValidations
    absorbed.clinic_invoices.reset
  end

  # The kept patient without a contact takes the other's (its appointments come along); with one,
  # the other contact's appointments move to it.
  def move_contact
    contact = absorbed.contact
    return if contact.blank? || contact == keeper.contact

    if keeper.contact.blank?
      absorbed.update_columns(contact_id: nil) # rubocop:disable Rails/SkipsModelValidations
      keeper.contact = contact
    else
      contact.appointments.update_all(contact_id: keeper.contact_id) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
