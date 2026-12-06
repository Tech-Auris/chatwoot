class CreatePatients < ActiveRecord::Migration[7.1]
  def change
    create_table :patients do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :contact, foreign_key: { on_delete: :nullify }
      t.string :name, null: false
      t.string :phone_number
      t.string :email
      t.string :cpf
      t.date :birth_date
      t.string :health_insurance
      t.string :erp_patient_id
      t.text :patient_notes
      t.timestamps
    end
    add_index :patients, [:account_id, :cpf]
    add_index :patients, [:account_id, :phone_number]
  end
end
