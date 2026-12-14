class CreateFieldVersions < ActiveRecord::Migration[7.1]
  def change
    create_table :field_versions do |t|
      t.references :account, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.string :versionable_type, null: false
      t.bigint :versionable_id, null: false
      t.string :field, null: false
      t.jsonb :value, null: false
      t.string :actor_type, null: false
      t.bigint :actor_id
      t.string :actor_label
      t.string :source, null: false
      t.datetime :created_at, null: false
    end

    add_index :field_versions, %i[versionable_type versionable_id field created_at], name: 'index_field_versions_on_versionable_and_field'
    add_index :field_versions, :account_id
  end
end
