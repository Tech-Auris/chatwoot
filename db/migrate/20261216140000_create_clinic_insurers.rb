class CreateClinicInsurers < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    # listed = only the insurers registered; all = every insurer; none = private only; unset = not answered.
    add_column :clinic_units, :insurance_acceptance, :string, default: 'unset', null: false

    create_table :clinic_private_payment_methods do |t|
      t.references :clinic_unit, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.string :payment_method, null: false
      t.string :notes
      t.string :integration_code
      t.boolean :active, default: true, null: false
      t.string :legacy_id
      t.timestamps
    end

    create_table :clinic_price_tables do |t|
      t.references :clinic_unit, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.string :notes
      t.boolean :active, default: true, null: false
      t.string :legacy_id
      t.timestamps
    end

    add_index :clinic_private_payment_methods, %i[clinic_unit_id payment_method], unique: true
    add_index :clinic_price_tables, %i[clinic_unit_id name], unique: true

    create_table :clinic_insurers do |t|
      t.references :clinic_unit, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.string :ans_code
      t.string :integration_code
      t.text :notes
      t.string :plans_scope, default: 'all', null: false
      t.boolean :active, default: true, null: false
      t.string :legacy_id
      t.timestamps
    end

    create_table :clinic_insurance_plans do |t|
      t.references :clinic_insurer, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.string :code
      t.string :kind
      t.string :integration_code
      t.text :notes
      t.boolean :excluded, default: false, null: false
      t.string :exclusion_reason
      t.boolean :active, default: true, null: false
      t.string :legacy_id
      t.timestamps
    end
  end
end
