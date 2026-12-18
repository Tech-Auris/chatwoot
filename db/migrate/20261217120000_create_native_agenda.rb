class CreateNativeAgenda < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    # A booking made at the front desk has no conversation; the contact stays required.
    change_column_null :appointments, :conversation_id, true
    add_reference :appointments, :professional, foreign_key: { on_delete: :nullify }, index: false
    add_reference :appointments, :clinic_unit, foreign_key: { on_delete: :nullify }
    add_column :appointments, :ends_at, :datetime
    add_column :appointments, :arrived_at, :datetime
    add_column :appointments, :walk_in, :boolean, default: false, null: false
    add_column :appointments, :return_visit, :boolean, default: false, null: false
    add_column :appointments, :notes, :text
    add_column :appointments, :created_via, :integer
    add_column :appointments, :cancel_reason, :string
    add_index :appointments, [:professional_id, :scheduled_for]

    add_reference :appointment_procedures, :clinic_procedure, foreign_key: { on_delete: :nullify }
    add_column :appointment_procedures, :payer_kind, :string
    add_reference :appointment_procedures, :clinic_insurer, foreign_key: { on_delete: :nullify }
    add_reference :appointment_procedures, :clinic_insurance_plan, foreign_key: { on_delete: :nullify }
    add_reference :appointment_procedures, :clinic_private_payment_method, foreign_key: { on_delete: :nullify }
    add_column :appointment_procedures, :amount_cents, :integer

    create_table :schedule_blocks do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :clinic_unit, null: false, foreign_key: { on_delete: :cascade }
      t.references :professional, foreign_key: { on_delete: :cascade }
      t.datetime :starts_at, null: false
      t.datetime :ends_at, null: false
      t.string :reason
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
    add_index :schedule_blocks, [:account_id, :starts_at]
  end
end
