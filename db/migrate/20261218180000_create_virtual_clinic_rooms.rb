class CreateVirtualClinicRooms < ActiveRecord::Migration[7.1]
  def change
    add_column :virtual_clinic_threads, :kind, :integer, null: false, default: 0
    add_column :virtual_clinic_threads, :name, :string
    add_reference :virtual_clinic_messages, :author, foreign_key: { to_table: :users, on_delete: :nullify }
    add_column :virtual_clinic_messages, :agent_key, :string

    create_table :virtual_clinic_room_members do |t|
      t.references :thread, null: false, foreign_key: { to_table: :virtual_clinic_threads, on_delete: :cascade }
      t.references :user, foreign_key: { on_delete: :cascade }
      t.string :agent_key
      t.timestamps
    end
    add_index :virtual_clinic_room_members, %i[thread_id user_id], unique: true, where: 'user_id IS NOT NULL'
    add_index :virtual_clinic_room_members, %i[thread_id agent_key], unique: true, where: 'agent_key IS NOT NULL'
  end
end
