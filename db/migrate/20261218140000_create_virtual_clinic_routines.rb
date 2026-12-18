class CreateVirtualClinicRoutines < ActiveRecord::Migration[7.1]
  def change
    create_routines
    create_runs
    add_column :virtual_clinic_messages, :run_id, :bigint
    add_index :virtual_clinic_messages, :run_id
  end

  private

  def create_routines
    create_table :virtual_clinic_routines do |t|
      t.references :account, null: false, foreign_key: true
      t.string :agent_key, null: false
      t.references :owner, null: false, foreign_key: { to_table: :users, on_delete: :cascade }
      t.text :prompt, null: false
      t.integer :trigger_type, null: false, default: 0
      t.jsonb :schedule, null: false, default: {}
      t.string :timezone
      t.string :event_key
      t.datetime :next_run_at
      t.datetime :last_run_at
      t.integer :status, null: false, default: 0
      t.integer :consecutive_failures, null: false, default: 0
      t.boolean :silent, null: false, default: false
      t.timestamps
    end
    add_index :virtual_clinic_routines, %i[status next_run_at]
  end

  def create_runs
    create_table :virtual_clinic_routine_runs do |t|
      t.references :routine, foreign_key: { to_table: :virtual_clinic_routines, on_delete: :nullify }
      t.references :account, null: false, foreign_key: true
      t.string :agent_key, null: false
      t.references :user, foreign_key: { on_delete: :nullify }
      t.integer :kind, null: false, default: 0
      t.integer :status, null: false, default: 0
      t.decimal :cost_usd, precision: 12, scale: 6
      t.text :prompt
      t.text :result
      t.bigint :thread_id
      t.bigint :message_id
      t.string :requested_by_agent
      t.jsonb :details, null: false, default: {}
      t.datetime :started_at
      t.datetime :finished_at
      t.timestamps
    end
    add_index :virtual_clinic_routine_runs, %i[account_id kind created_at]
  end
end
