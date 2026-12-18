class CreateVirtualClinicAgents < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/MethodLength
    create_table :virtual_clinic_agents do |t|
      t.references :account, null: false, foreign_key: true
      t.string :key, null: false
      t.string :name, null: false
      t.string :role
      t.text :scope
      t.text :instructions
      t.integer :origin, null: false, default: 0
      t.boolean :enabled, null: false, default: true
      t.string :template
      t.string :model
      t.boolean :charts, null: false, default: false
      t.jsonb :delegates_to, null: false, default: []
      t.jsonb :suggestions, null: false, default: []
      t.jsonb :who_can_talk, null: false, default: []
      t.jsonb :avatar, null: false, default: {}
      t.jsonb :desk, null: false, default: {}
      t.timestamps
    end
    add_index :virtual_clinic_agents, %i[account_id key], unique: true
  end
end
