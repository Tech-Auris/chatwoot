class AddRecurrenceToCampaigns < ActiveRecord::Migration[7.1]
  def change
    change_table :campaigns, bulk: true do |t|
      t.jsonb :recurrence_rule
      t.integer :recurrence_status
      t.datetime :next_run_at
      t.integer :resend_after_days, default: 30, null: false
      t.references :parent_campaign, foreign_key: { to_table: :campaigns, on_delete: :cascade }, index: true
      t.string :skipped_reason
      t.integer :skipped_recent_count, default: 0, null: false
      t.index :next_run_at
    end
  end
end
