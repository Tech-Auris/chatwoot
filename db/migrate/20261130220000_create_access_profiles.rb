class CreateAccessProfiles < ActiveRecord::Migration[7.1]
  def change
    create_table :access_profiles do |t|
      t.references :account, null: false, foreign_key: true
      t.string :name, null: false
      t.text :description
      t.integer :base_role, null: false, default: 0
      t.jsonb :permissions, null: false, default: {}
      t.timestamps
    end
    add_index :access_profiles, 'account_id, lower(name)', unique: true, name: 'index_access_profiles_on_account_id_and_lower_name'

    add_reference :account_users, :access_profile, foreign_key: { on_delete: :nullify }
  end
end
