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
    { 'id' => '1', 'cliente_id' => account.id.to_s, 'identifier' => '5511999998888', 'full_name' => 'Maria da Silva',
      'phone_number' => '5511999998888', 'e-mail' => 'maria@example.com', 'birth_date' => '01/03/1990', 'cpf' => '529.982.247-25',
      'info' => 'Prefere manhã', 'patient_id_ERP' => '123', 'idioma' => 'Português' }.merge(attributes)
  end

  def import(apply: true)
    described_class.new(patient_csv: csv_path, apply: apply).perform
  end

  after { FileUtils.rm_f(csv_path) }

  it 'fills the contact found by the phone number and is idempotent' do
    contact = create(:contact, account: account, name: 'Mari WhatsApp', phone_number: '+5511999998888')
    write_csv(row)

    expect(import).to eq([])
    expect(contact.reload).to have_attributes(name: 'Maria da Silva', email: 'maria@example.com', cpf: '52998224725',
                                              birth_date: Date.new(1990, 3, 1), patient_notes: 'Prefere manhã',
                                              erp_patient_id: '123', language_id: portuguese.id)
    expect(import).to eq([])
  end

  it 'only compares on a dry run' do
    contact = create(:contact, account: account, name: 'Mari', phone_number: '+5511999998888')
    write_csv(row)

    expect(import(apply: false)).to eq(["conta #{account.id}, contato #{contact.id}: diferente (name, email, cpf, birth_date, " \
                                        'erp_patient_id, patient_notes, language_id)'])
    expect(contact.reload.cpf).to be_nil
  end

  it 'matches the number without the ninth digit and then by identifier' do
    by_phone = create(:contact, account: account, phone_number: '+551199998888')
    by_identifier = create(:contact, account: account, identifier: 'abc@lid')
    write_csv(row('e-mail' => '', 'cpf' => ''),
              row('id' => '2', 'phone_number' => '', 'identifier' => 'abc@lid', 'full_name' => 'João', 'e-mail' => '', 'cpf' => ''))

    expect(import).to eq([])
    expect(by_phone.reload.name).to eq('Maria da Silva')
    expect(by_identifier.reload.name).to eq('João')
  end

  it 'lists what it could not import and keeps the current values' do
    create(:contact, account: account, email: 'maria@example.com')
    contact = create(:contact, account: account, name: 'Mari', phone_number: '+5511999998888')
    write_csv(row('cpf' => '111.222.333-44', 'birth_date' => 'março de 90', 'idioma' => 'klingon'),
              row('id' => '2', 'phone_number' => '5521988887777', 'identifier' => ''))

    expect(import).to contain_exactly(
      "conta #{account.id}, paciente 2: sem contato no AurisChat",
      "conta #{account.id}, paciente 1: e-mail maria@example.com já é de outro contato",
      "conta #{account.id}, paciente 1: CPF 111.222.333-44 inválido",
      "conta #{account.id}, paciente 1: data de nascimento março de 90 inválida",
      "conta #{account.id}, paciente 1: idioma klingon fora do catálogo"
    )
    expect(contact.reload).to have_attributes(name: 'Maria da Silva', email: nil, cpf: nil, birth_date: nil, language_id: nil)
  end

  it 'keeps the e-mail the contact already has' do
    contact = create(:contact, account: account, phone_number: '+5511999998888', email: 'outro@example.com')
    write_csv(row)

    expect(import).to eq(["conta #{account.id}, paciente 1: e-mail maria@example.com diferente do contato (outro@example.com)"])
    expect(contact.reload.email).to eq('outro@example.com')
  end

  it 'skips the internal accounts and creates no contact' do
    write_csv(row('cliente_id' => '150'))

    expect { expect(import).to eq([]) }.not_to change(Contact, :count)
  end
end
