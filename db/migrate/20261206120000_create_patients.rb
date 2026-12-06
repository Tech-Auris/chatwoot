# The clinic's patients, migrated from the Supabase `patient` table: the columns keep its names
# (full_name, info, patient_id_erp for "patient_id_ERP") so the n8n flows change as little as possible.
# One contact holds at most one patient for now.
class CreatePatients < ActiveRecord::Migration[7.1]
  def change
    create_table :patients do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :contact, foreign_key: { on_delete: :nullify }, index: { unique: true }
      t.string :full_name, null: false
      t.string :phone_number
      t.string :email
      t.string :cpf
      t.date :birth_date
      t.string :health_insurance
      t.string :patient_id_erp
      t.text :info
      t.timestamps
    end
    add_index :patients, [:account_id, :cpf]
    add_index :patients, [:account_id, :phone_number]
  end
end
