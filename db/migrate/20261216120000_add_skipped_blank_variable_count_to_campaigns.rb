class AddSkippedBlankVariableCountToCampaigns < ActiveRecord::Migration[7.1]
  def change
    add_column :campaigns, :skipped_blank_variable_count, :integer, default: 0, null: false
  end
end
