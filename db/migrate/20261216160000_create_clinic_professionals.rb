class CreateClinicProfessionals < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    create_table :professionals do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.string :prefix
      t.string :name, null: false
      t.string :integration_code
      t.string :council
      t.string :council_number
      t.string :council_uf
      t.string :rqe
      t.string :age_scope, default: 'unset', null: false
      t.integer :min_age
      t.integer :max_age
      t.string :age_note
      t.text :education, array: true, default: [], null: false
      t.text :differentials, array: true, default: [], null: false
      t.text :experiences, array: true, default: [], null: false
      t.text :symptoms, array: true, default: [], null: false
      t.text :conditions, array: true, default: [], null: false
      t.text :when_to_seek
      t.string :instagram_url
      t.string :private_payment_note
      t.string :absence_reason
      t.string :absence_note
      t.string :color
      t.references :user, foreign_key: { on_delete: :nullify }
      t.boolean :active, default: true, null: false
      t.string :legacy_id
      t.timestamps
    end

    create_table :specialties do |t|
      t.references :account, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.timestamps
    end
    add_index :specialties, 'account_id, lower(name)', unique: true, name: 'index_specialties_on_account_and_lower_name'

    create_table :professional_specialties do |t|
      t.references :professional, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :specialty, null: false, foreign_key: { on_delete: :cascade }
      t.timestamps
    end
    add_index :professional_specialties, %i[professional_id specialty_id], unique: true

    # Where the professional works, and which of the unit's insurers they take there:
    # all = every insurer the unit takes, minus the excluded ones; listed = only the listed ones.
    create_table :professional_units do |t|
      t.references :professional, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :clinic_unit, null: false, foreign_key: { on_delete: :cascade }
      t.string :insurers_scope, default: 'all', null: false
      t.timestamps
    end
    add_index :professional_units, %i[professional_id clinic_unit_id], unique: true

    create_table :professional_unit_insurers do |t|
      t.references :professional_unit, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :clinic_insurer, null: false, foreign_key: { on_delete: :cascade }
      t.boolean :excluded, default: false, null: false
      t.string :exclusion_reason
      t.timestamps
    end
    add_index :professional_unit_insurers, %i[professional_unit_id clinic_insurer_id], unique: true, name: 'index_professional_unit_insurers_unique'

    create_table :professional_schedules do |t|
      t.references :professional_unit, null: false, foreign_key: { on_delete: :cascade }
      t.integer :weekday, null: false
      t.time :starts_at, null: false
      t.time :ends_at, null: false
      t.string :note
      t.timestamps
    end

    create_table :professional_prices do |t|
      t.references :professional_unit, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :clinic_procedure, null: false, foreign_key: { on_delete: :cascade }
      t.references :clinic_insurer, foreign_key: { on_delete: :cascade }
      t.references :clinic_insurance_plan, foreign_key: { on_delete: :cascade }
      t.string :price_state, null: false
      t.integer :amount_cents
      t.string :notes
      t.boolean :active, default: true, null: false
      t.string :legacy_id
      t.timestamps
    end
    add_index :professional_prices, %i[professional_unit_id clinic_procedure_id clinic_insurer_id clinic_insurance_plan_id],
              unique: true, nulls_not_distinct: true, name: 'index_professional_prices_unique'
  end
end
