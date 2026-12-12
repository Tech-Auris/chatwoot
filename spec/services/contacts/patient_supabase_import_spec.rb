require 'rails_helper'

RSpec.describe Contacts::PatientSupabaseImport do
  let(:account) { create(:account) }
  let(:csv_path) { Rails.root.join('tmp', "patient_import_#{SecureRandom.hex(4)}.csv").to_s }
  let(:header) { %w[id cliente_id identifier full_name phone_number e-mail birth_date cpf info patient_id_ERP idioma] }
  let!(:portuguese) { create(:language, code: 'pt-br', name: 'Português', position: 1) }

  def write_csv(*lines)
    CSV.open(csv_path, 'w') do |csv|
      csv << header
      lines.each { |line| csv << header.map { |column| line[column] } }
    end
  end

  def row(attributes = {})
    { 'id' => '501', 'cliente_id' => account.id.to_s, 'identifier' => '5511999998888', 'full_name' => 'Maria da Silva',
      'phone_number' => '5511999998888', 'e-mail' => 'Maria@Example.com', 'birth_date' => '01/03/1990', 'cpf' => '529.982.247-25',
      'info' => 'Prefere manhã', 'patient_id_ERP' => '123', 'idioma' => 'Português' }.merge(attributes)
  end

  def import(apply: true)
    described_class.new(patient_csv: csv_path, apply: apply).perform
  end

  after { FileUtils.rm_f(csv_path) }

  it 'creates the patient with the Supabase id, linked to the contact, and is idempotent' do
    contact = create(:contact, account: account, phone_number: '+5511999998888')
    write_csv(row)

    expect(import).to eq([])
    expect(Patient.find(501)).to have_attributes(account_id: account.id, contact_id: contact.id, full_name: 'Maria da Silva',
                                                 phone_number: '+5511999998888', email: 'maria@example.com', cpf: '52998224725',
                                                 birth_date: Date.new(1990, 3, 1), info: 'Prefere manhã', patient_id_erp: '123')
    expect(contact.reload.language_id).to eq(portuguese.id)
    expect { expect(import).to eq([]) }.not_to change(Patient, :count)
    expect(create(:patient, account: account).id).to be > 501
  end

  it 'only compares on a dry run' do
    create(:contact, account: account, phone_number: '+5511999998888')
    write_csv(row)

    expect(import(apply: false)).to contain_exactly("conta #{account.id}, paciente 501: falta no AurisChat",
                                                    /contato \d+: idioma diferente/)
    expect(Patient.count).to eq(0)
  end

  it 'links by the number without the ninth digit, then by identifier, and imports the rest unlinked' do
    by_phone = create(:contact, account: account, phone_number: '+551199998888')
    by_identifier = create(:contact, account: account, identifier: 'abc@lid')
    write_csv(row('idioma' => ''),
              row('id' => '502', 'phone_number' => '', 'identifier' => 'abc@lid', 'full_name' => 'João', 'e-mail' => ''),
              row('id' => '503', 'phone_number' => '5521988887777', 'identifier' => '', 'full_name' => 'Ana', 'e-mail' => ''))

    expect(import).to eq(["conta #{account.id}, paciente 503: sem contato no AurisChat, importado sem vínculo"])
    expect(Patient.where(id: [501, 502, 503]).order(:id).pluck(:contact_id)).to eq([by_phone.id, by_identifier.id, nil])
  end

  it 'leaves the invalid values empty and lists them' do
    create(:contact, account: account, phone_number: '+5511999998888')
    write_csv(row('cpf' => '111.222.333-44', 'birth_date' => 'março de 90', 'e-mail' => 'maria@', 'idioma' => 'klingon'),
              row('id' => '504', 'cliente_id' => '999999'))

    expect(import).to contain_exactly(
      'conta 999999, paciente 504: conta 999999 não encontrada',
      "conta #{account.id}, paciente 501: e-mail maria@ inválido",
      "conta #{account.id}, paciente 501: CPF 111.222.333-44 inválido",
      "conta #{account.id}, paciente 501: data de nascimento março de 90 inválida",
      "conta #{account.id}, paciente 501: idioma klingon fora do catálogo"
    )
    expect(Patient.find(501)).to have_attributes(email: nil, cpf: nil, birth_date: nil)
    expect(Patient.exists?(504)).to be(false)
  end

  it 'links one patient per contact and imports the others unlinked' do
    contact = create(:contact, account: account, phone_number: '+5511999998888')
    write_csv(row('idioma' => ''), row('id' => '502', 'full_name' => 'Filho', 'idioma' => ''))

    expect(import).to eq(["conta #{account.id}, paciente 502: contato #{contact.id} já tem o paciente 501, importado sem vínculo"])
    expect(Patient.where(id: [501, 502]).order(:id).pluck(:contact_id)).to eq([contact.id, nil])
    expect(import).to eq(["conta #{account.id}, paciente 502: contato #{contact.id} já tem o paciente 501, importado sem vínculo"])
  end
end
