class CreateDashboardMigrationRuns < ActiveRecord::Migration[7.1]
  def change
    create_table :dashboard_migration_runs do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :super_admin, foreign_key: { to_table: :users, on_delete: :nullify }
      t.boolean :apply, default: false, null: false
      t.string :status, default: 'running', null: false
      t.jsonb :report, default: {}, null: false
      t.text :error
      t.timestamps
    end
  end
end
