class CreateVirtualClinicPendingActions < ActiveRecord::Migration[7.1]
  def change
    create_table :virtual_clinic_pending_actions do |t|
      t.references :account, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.references :message, foreign_key: { to_table: :virtual_clinic_messages, on_delete: :nullify }
      t.references :run, foreign_key: { to_table: :virtual_clinic_routine_runs, on_delete: :nullify }
      t.string :agent_key, null: false
      t.string :action_key, null: false
      t.jsonb :params, null: false, default: {}
      t.jsonb :original_params, null: false, default: {}
      t.text :reason
      t.integer :status, null: false, default: 0
      t.string :token_digest, null: false
      t.references :decided_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :decided_at
      t.text :error
      t.timestamps
    end
    add_index :virtual_clinic_pending_actions, %i[account_id user_id status]
  end
end
