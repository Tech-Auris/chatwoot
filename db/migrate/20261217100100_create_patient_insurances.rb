class CreatePatientInsurances < ActiveRecord::Migration[7.1]
  def change
    create_table :patient_insurances do |t|
      t.references :patient, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :insurer, null: false, foreign_key: { to_table: :clinic_insurers }
      t.references :insurance_plan, foreign_key: { to_table: :clinic_insurance_plans, on_delete: :nullify }
      t.string :card_number, null: false
      t.date :card_valid_until
      t.boolean :primary, default: false, null: false
      t.timestamps
    end
    add_index :patient_insurances, %i[patient_id insurer_id card_number], unique: true, name: 'index_patient_insurances_on_card'

    # The insurer's card rule, checked on the patient's card.
    change_table :clinic_insurers, bulk: true do |t|
      t.integer :card_min_digits
      t.integer :card_max_digits
      t.boolean :card_validity_required, default: false, null: false
    end
  end
end
