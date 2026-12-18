class CreateVirtualClinicMemories < ActiveRecord::Migration[7.1]
  def change
    create_table :virtual_clinic_memories do |t|
      t.references :account, null: false, foreign_key: true, index: false
      t.string :agent_key
      t.integer :scope, null: false, default: 0
      t.references :user, foreign_key: { on_delete: :cascade }
      t.text :text, null: false
      t.integer :origin, null: false, default: 0
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :deleted_at
      t.timestamps
    end
    add_index :virtual_clinic_memories, %i[account_id deleted_at]
  end
end
