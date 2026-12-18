class CreatePlanUpgradeEvents < ActiveRecord::Migration[7.1]
  def change
    create_table :plan_upgrade_events do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.integer :kind, null: false
      t.string :screen, null: false
      t.datetime :created_at, null: false
    end
    add_index :plan_upgrade_events, [:account_id, :created_at]
  end
end
