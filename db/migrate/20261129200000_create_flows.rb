class CreateFlows < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/AbcSize,Metrics/MethodLength
    create_table :flows do |t|
      t.references :account, null: false, index: true
      t.string :name, null: false
      t.text :description
      t.integer :status, null: false, default: 0
      t.jsonb :trigger, null: false, default: {}
      t.jsonb :settings, null: false, default: {}
      t.jsonb :draft_graph, null: false, default: {}
      t.text :secrets
      t.bigint :published_version_id
      t.bigint :created_by_id
      t.bigint :updated_by_id
      t.integer :priority, null: false, default: 0
      t.string :system_key
      t.integer :lock_version, null: false, default: 0
      t.datetime :activated_at
      t.datetime :draft_updated_at
      t.datetime :deleted_at
      t.timestamps
    end
    add_index :flows, %i[account_id system_key], unique: true, where: 'system_key IS NOT NULL'

    create_table :flow_versions do |t|
      t.references :flow, null: false, index: true
      t.integer :number, null: false
      t.jsonb :graph, null: false, default: {}
      t.jsonb :trigger, null: false, default: {}
      t.jsonb :settings, null: false, default: {}
      t.boolean :test, null: false, default: false
      t.bigint :published_by_id
      t.datetime :published_at
      t.timestamps
    end

    create_table :flow_executions do |t|
      t.references :account, null: false, index: true
      t.references :flow, null: false, index: false
      t.references :flow_version, null: false, index: true
      t.references :conversation, null: false, index: false
      t.references :contact, null: false, index: false
      t.integer :status, null: false, default: 0
      t.string :current_node_id
      t.string :waiting_for
      t.datetime :due_at
      t.datetime :reminder_due_at
      t.integer :attempts, null: false, default: 0
      t.jsonb :context, null: false, default: {}
      t.boolean :ai_enabled_before, null: false, default: true
      t.bigint :last_message_id
      t.string :started_by, null: false
      t.string :ended_reason
      t.bigint :replaced_by_id
      t.datetime :started_at, null: false
      t.datetime :ended_at
      t.timestamps
    end
    # One unfinished execution per conversation (running, waiting, executing).
    add_index :flow_executions, :conversation_id, unique: true, where: 'status IN (0, 1, 2)', name: 'uniq_flow_executions_active_conversation'
    add_index :flow_executions, %i[conversation_id started_at]
    add_index :flow_executions, %i[status due_at]
    add_index :flow_executions, %i[status reminder_due_at]
    add_index :flow_executions, %i[contact_id flow_id started_at]
    add_index :flow_executions, %i[flow_id status]

    create_table :flow_execution_events do |t|
      t.references :flow_execution, null: false, index: true
      t.bigint :account_id, null: false
      t.bigint :conversation_id, null: false
      t.string :node_id
      t.string :node_type
      t.string :kind, null: false
      t.jsonb :data, null: false, default: {}
      t.datetime :created_at, null: false
    end
    add_index :flow_execution_events, :created_at
  end
end
