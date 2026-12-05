class AddPatientFieldsToContacts < ActiveRecord::Migration[7.1]
  disable_ddl_transaction!

  def change
    add_column :contacts, :cpf, :string
    add_column :contacts, :birth_date, :date
    add_column :contacts, :health_insurance, :string
    add_column :contacts, :erp_patient_id, :string
    add_column :contacts, :patient_notes, :text
    add_index :contacts, [:account_id, :cpf], where: 'cpf IS NOT NULL', algorithm: :concurrently
  end
end
