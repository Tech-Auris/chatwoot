class CreateFlowVariables < ActiveRecord::Migration[7.1]
  def change
    create_table :flow_variables do |t|
      t.references :account, null: false, index: false
      t.string :key, null: false
      t.text :value, null: false, default: ''
      t.timestamps
    end
    add_index :flow_variables, [:account_id, :key], unique: true

    # The account-wide "Execuções" tab lists every run of the account, newest first.
    add_index :flow_executions, [:account_id, :started_at]
  end
end
