# Copies the Supabase `patient` table (the patient data the AI reads and writes) into `patients`,
# from a CSV export of it (all columns), keeping the Supabase ids. `cliente_id` is the account.
# The patient is linked to the contact found by the phone number (with or without the Brazilian
# ninth digit), then by `identifier`; without one it is imported unlinked. A contact holds one
# patient: when two rows land on the same contact, the first (lowest id) keeps it and the others
# are imported unlinked and listed. Columns keep the Supabase names.
#
# Only valid values are written: an invalid CPF, birth date, phone or e-mail is left empty and
# listed. `idioma` goes to the linked contact's language when it maps to the catalog. Rows are
# written with `upsert_all`, so the backfill fires no change history for each patient.
#
# Dry run unless `apply: true`. Either way it returns the pending rows plus what still differs
# between the CSV and `patients`: after the import only the pending rows are left, and that is
# the Supabase × AurisChat check.
class Contacts::PatientSupabaseImport
  COLUMNS = %w[account_id contact_id full_name phone_number email cpf birth_date patient_id_erp info].freeze

  def initialize(patient_csv:, account_id: nil, apply: false)
    @patient_csv = patient_csv
    @account_id = account_id&.to_i
    @apply = apply
    @problems = []
    @languages = Language.pluck(:code, :id).to_h
  end

  def perform
    patients = {}
    languages = {}
    @taken = Patient.where.not(contact_id: nil).pluck(:contact_id, :id).to_h
    rows.each do |line|
      contact = find_contact(line)
      patients[line['id'].to_i] = attributes_for(line, contact)
      languages[contact] = language_id(contact, line) if contact
    end
    import(patients, languages) if @apply
    compare(patients, languages)
    @problems
  end

  private

  def rows
    lines = CSV.read(@patient_csv, headers: true).select { |line| @account_id.nil? || line['cliente_id'].to_i == @account_id }
    account_ids = Account.where(id: lines.map { |line| line['cliente_id'].to_i }).pluck(:id).to_set
    lines.sort_by { |line| line['id'].to_i }.select do |line|
      account_ids.include?(line['cliente_id'].to_i) || pending(line, false, "conta #{line['cliente_id']} não encontrada")
    end
  end

  def find_contact(line)
    contacts = Contact.where(account_id: line['cliente_id'].to_i)
    contact = contacts.find_by(phone_number: phones(line['phone_number'])) ||
              (line['identifier'].present? && contacts.find_by(identifier: line['identifier'])) ||
              contacts.find_by(phone_number: phones(line['identifier']))
    return pending(line, nil, 'sem contato no AurisChat, importado sem vínculo') if contact.nil?
    return pending(line, nil, "contato #{contact.id} já tem o paciente #{@taken[contact.id]}, importado sem vínculo") if taken?(contact, line)

    @taken[contact.id] = line['id'].to_i
    contact
  end

  def taken?(contact, line)
    @taken.key?(contact.id) && @taken[contact.id] != line['id'].to_i
  end

  # "+55 11 99999-8888" with and without the ninth digit; numbers without a country code are Brazilian.
  def phones(value)
    digits = phone_digits(value)
    return [] if digits.nil?

    variants = [digits]
    variants << digits.sub(/\A(55\d{2})9(\d{8})\z/, '\1\2') << digits.sub(/\A(55\d{2})(\d{8})\z/, '\19\2') if digits.start_with?('55')
    variants.uniq.map { |number| "+#{number}" }
  end

  def phone_digits(value)
    digits = value.to_s.split('@').first.to_s.gsub(/\D/, '')
    return if digits.length < 10 || digits.length > 15

    digits.length <= 11 ? "55#{digits}" : digits
  end

  def attributes_for(line, contact)
    {
      'account_id' => line['cliente_id'].to_i,
      'contact_id' => contact&.id,
      'full_name' => line['full_name'].to_s.squish.presence || contact&.name.presence || "Paciente #{line['id']}",
      'phone_number' => phone_number(line),
      'email' => email(line),
      'cpf' => cpf(line),
      'birth_date' => birth_date(line),
      'patient_id_erp' => line['patient_id_ERP'].to_s.strip.presence,
      'info' => line['info'].to_s.strip.presence
    }
  end

  def phone_number(line)
    return if line['phone_number'].blank?

    digits = phone_digits(line['phone_number'])
    digits ? "+#{digits}" : pending(line, nil, "telefone #{line['phone_number']} inválido")
  end

  def email(line)
    email = line['e-mail'].to_s.strip.downcase
    return if email.blank?

    email.match?(Devise.email_regexp) ? email : pending(line, nil, "e-mail #{email} inválido")
  end

  def cpf(line)
    cpf = line['cpf'].to_s.gsub(/\D/, '').presence
    return cpf if cpf.nil? || BrDocumentChecksum.valid_cpf?(cpf)

    pending(line, nil, "CPF #{line['cpf']} inválido")
  end

  def birth_date(line)
    text = line['birth_date'].to_s.strip
    return if text.blank?

    Date.strptime(text, text.include?('/') ? '%d/%m/%Y' : '%Y-%m-%d')
  rescue Date::Error
    pending(line, nil, "data de nascimento #{text} inválida")
  end

  def language_id(contact, line)
    return contact.language_id if line['idioma'].blank?

    Patient.language_id_for(line['idioma'], @languages) || pending(line, contact.language_id, "idioma #{line['idioma']} fora do catálogo")
  end

  # Lists the row and returns `value` in place of the one it couldn't import.
  def pending(line, value, problem)
    @problems << "conta #{line['cliente_id']}, paciente #{line['id']}: #{problem}"
    value
  end

  # rubocop:disable Rails/SkipsModelValidations
  def import(patients, languages)
    Patient.transaction do
      if patients.any?
        now = Time.current
        Patient.upsert_all(patients.map { |id, attributes| attributes.merge('id' => id, 'created_at' => now, 'updated_at' => now) },
                           unique_by: :id, update_only: COLUMNS)
      end
      Patient.connection.reset_pk_sequence!(Patient.table_name)
      languages.each { |contact, language_id| contact.update_columns(language_id: language_id) if contact.language_id != language_id }
    end
  end
  # rubocop:enable Rails/SkipsModelValidations

  def compare(patients, languages)
    stored = Patient.where(id: patients.keys).index_by(&:id)
    patients.each do |id, attributes|
      patient = stored[id]
      next @problems << "conta #{attributes['account_id']}, paciente #{id}: falta no AurisChat" if patient.nil?

      different = COLUMNS.reject { |column| patient[column] == attributes[column] }
      @problems << "conta #{attributes['account_id']}, paciente #{id}: diferente (#{different.join(', ')})" if different.any?
    end
    languages.each do |contact, language_id|
      @problems << "conta #{contact.account_id}, contato #{contact.id}: idioma diferente" if contact.reload.language_id != language_id
    end
  end
end
