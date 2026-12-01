class AddFlowBackupToAutomationRules < ActiveRecord::Migration[7.1]
  def change
    add_column :automation_rules, :flow_backup, :jsonb
  end
end
