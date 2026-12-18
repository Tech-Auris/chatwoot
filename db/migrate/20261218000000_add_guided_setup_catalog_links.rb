# What the guided setup ("Cadastro guiado") records beyond the existing clinic tables: the price of a
# procedure in each extra price table (no row = same as the private price), the insurer plans a
# procedure takes when no specific professional is needed, the price table of a professional's
# private price line, and specialties created from the wizard waiting for the Auris team's review.
class AddGuidedSetupCatalogLinks < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/MethodLength
    create_table :clinic_procedure_prices do |t|
      t.references :clinic_procedure, null: false, foreign_key: { on_delete: :cascade }
      t.references :clinic_price_table, null: false, foreign_key: { on_delete: :cascade }
      t.string :price_state, null: false
      t.integer :amount_cents
      t.boolean :active, null: false, default: true
      t.timestamps
      t.index %i[clinic_procedure_id clinic_price_table_id], unique: true, name: 'index_clinic_procedure_prices_unique'
    end

    create_table :clinic_procedure_coverages do |t|
      t.references :clinic_procedure, null: false, foreign_key: { on_delete: :cascade }
      t.references :clinic_insurer, null: false, foreign_key: { on_delete: :cascade }
      t.references :clinic_insurance_plan, foreign_key: { on_delete: :cascade }
      t.timestamps
      t.index %i[clinic_procedure_id clinic_insurer_id clinic_insurance_plan_id], unique: true, nulls_not_distinct: true,
                                                                                  name: 'index_clinic_procedure_coverages_unique'
    end

    add_reference :professional_prices, :clinic_price_table, foreign_key: { on_delete: :cascade }
    remove_index :professional_prices, %i[professional_unit_id clinic_procedure_id clinic_insurer_id clinic_insurance_plan_id],
                 unique: true, nulls_not_distinct: true, name: 'index_professional_prices_unique'
    add_index :professional_prices, %i[professional_unit_id clinic_procedure_id clinic_insurer_id clinic_insurance_plan_id clinic_price_table_id],
              unique: true, nulls_not_distinct: true, name: 'index_professional_prices_unique'

    add_column :specialties, :pending_review, :boolean, null: false, default: false
  end
end
