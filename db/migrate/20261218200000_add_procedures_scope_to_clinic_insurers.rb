# An insurer the unit takes can cover every procedure of the unit (`procedures_scope` all) instead of
# only the procedures with a specific link (`listed`, the default). With `all`, the procedures it does
# NOT cover are listed one by one as exclusions. Partnerships and discount tables are price tables,
# never insurers, so they cannot take the rule.
class AddProceduresScopeToClinicInsurers < ActiveRecord::Migration[7.1]
  def change
    add_column :clinic_insurers, :procedures_scope, :string, default: 'listed', null: false

    create_table :clinic_insurer_procedure_exclusions do |t|
      t.references :clinic_insurer, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :clinic_procedure, null: false, index: { name: 'index_clinic_insurer_procedure_exclusions_on_procedure' },
                                      foreign_key: { on_delete: :cascade }
      t.string :notes
      t.string :legacy_id
      t.timestamps
      t.index %i[clinic_insurer_id clinic_procedure_id], unique: true, name: 'index_clinic_insurer_procedure_exclusions_unique'
    end
  end
end
