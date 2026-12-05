# Copies the Supabase `patient` table (the patient data the AI reads and writes) into the
# contacts, from a CSV export of it (all columns). `cliente_id` is the account; inside it a
# row matches the contact by the phone number (with or without the Brazilian ninth digit),
# then by `identifier`. A row without a contact creates nothing: a contact without a
# conversation is no use to the AI.
#
# Only valid values are written: an invalid CPF or birth date, an e-mail another contact
# already uses (or a contact that already has another e-mail) and a language outside the
# catalog are left out and listed. Contacts are written with `update_columns`, so the
# backfill fires no webhook, automation or change history for each patient.
#
# Dry run unless `apply: true`. Either way it returns the pending rows plus what still
# differs between the CSV and the contacts: after the import only the pending rows are
# left, and that is the Supabase × AurisChat check.
class Contacts::PatientSupabaseImport
  INTERNAL_ACCOUNT_IDS = [150, 151].freeze
  LANGUAGE_ALIASES = { 'portugues' => 'pt-br', 'portuguese' => 'pt-br', 'ingles' => 'en-us', 'english' => 'en-us',
                       'espanhol' => 'es-es', 'spanish' => 'es-es', 'frances' => 'fr-fr', 'french' => 'fr-fr' }.freeze

  def initialize(patient_csv:, account_id: nil, apply: false)
    @patient_csv = patient_csv
    @account_id = account_id&.to_i
    @apply = apply
    @problems = []
    @languages = Language.pluck(:code, :id).to_h
    @emails = Set.new
  end

  def perform
    rows_by_contact.each do |contact, line|
      attributes = attributes_for(contact, line)
      contact.update_columns(attributes.merge(updated_at: Time.current)) if @apply && changed?(contact, attributes) # rubocop:disable Rails/SkipsModelValidations
      compare(contact, attributes)
    end
    @problems
  end

  private

  # { contact => line }, the row with the highest id winning when two rows find the same contact.
  def rows_by_contact
    rows.sort_by { |line| line['id'].to_i }.each_with_object({}) do |line, matches|
      contact = find_contact(line)
      next @problems << "#{label(line)}: sem contato no AurisChat" if contact.nil?

      @problems << "#{label(line)}: contato #{contact.id} já veio de outra linha, fica esta" if matches.key?(contact)
      matches[contact] = line
    end
  end

  def rows
    CSV.read(@patient_csv, headers: true).reject do |line|
      account_id = line['cliente_id'].to_i
      INTERNAL_ACCOUNT_IDS.include?(account_id) || (@account_id && account_id != @account_id)
    end
  end

  def find_contact(line)
    contacts = Contact.where(account_id: line['cliente_id'].to_i)
    contacts.find_by(phone_number: phones(line['phone_number'])) ||
      (line['identifier'].present? && contacts.find_by(identifier: line['identifier'])) ||
      contacts.find_by(phone_number: phones(line['identifier']))
  end

  # "+55 11 99999-8888" with and without the ninth digit; numbers without a country code are Brazilian.
  def phones(value)
    digits = value.to_s.split('@').first.to_s.gsub(/\D/, '')
    return [] if digits.length < 10

    digits = "55#{digits}" if digits.length <= 11
    variants = [digits]
    variants << digits.sub(/\A(55\d{2})9(\d{8})\z/, '\1\2') << digits.sub(/\A(55\d{2})(\d{8})\z/, '\19\2') if digits.start_with?('55')
    variants.uniq.map { |number| "+#{number}" }
  end

  def attributes_for(contact, line)
    {
      name: line['full_name'].to_s.squish.presence || contact.name,
      email: email(contact, line),
      cpf: cpf(line),
      birth_date: birth_date(line),
      erp_patient_id: line['patient_id_ERP'].to_s.strip.presence,
      patient_notes: line['info'].to_s.strip.presence,
      language_id: language_id(contact, line)
    }
  end

  def email(contact, line)
    email = line['e-mail'].to_s.strip.downcase
    return contact.email if email.blank? || email == contact.email
    return pending(line, contact.email, "e-mail #{email} inválido") unless email.match?(Devise.email_regexp)
    return pending(line, contact.email, "e-mail #{email} diferente do contato (#{contact.email})") if contact.email.present?
    return pending(line, contact.email, "e-mail #{email} já é de outro contato") if email_taken?(contact, email)

    @emails << [contact.account_id, email]
    email
  end

  def email_taken?(contact, email)
    @emails.include?([contact.account_id, email]) ||
      Contact.where(account_id: contact.account_id, email: email).where.not(id: contact.id).exists?
  end

  def cpf(line)
    cpf = line['cpf'].to_s.gsub(/\D/, '').presence
    return cpf if cpf.nil? || BrDocumentChecksum.valid_cpf?(cpf)

    pending(line, nil, "CPF #{line['cpf']} inválido")
  end

  def birth_date(line)
    text = line['birth_date'].to_s.strip
    return if text.blank?

    format = text.include?('/') ? '%d/%m/%Y' : '%Y-%m-%d'
    Date.strptime(text, format)
  rescue Date::Error
    pending(line, nil, "data de nascimento #{text} inválida")
  end

  def language_id(contact, line)
    text = I18n.transliterate(line['idioma'].to_s.strip.downcase).tr('_', '-')
    return contact.language_id if text.blank?

    code = LANGUAGE_ALIASES[text] || @languages.keys.find { |key| key == text || key.split('-').first == text }
    @languages[code] || pending(line, contact.language_id, "idioma #{line['idioma']} fora do catálogo")
  end

  # Lists the row and keeps `value` in place of the one it couldn't import.
  def pending(line, value, problem)
    @problems << "#{label(line)}: #{problem}"
    value
  end

  def changed?(contact, attributes)
    attributes.any? { |column, value| contact[column] != value }
  end

  def compare(contact, attributes)
    different = attributes.keys.reject { |column| contact[column] == attributes[column] }
    @problems << "conta #{contact.account_id}, contato #{contact.id}: diferente (#{different.join(', ')})" if different.any?
  end

  def label(line)
    "conta #{line['cliente_id']}, paciente #{line['id']}"
  end
end
