class CreateVirtualClinicPins < ActiveRecord::Migration[7.1]
  def change
    create_table :virtual_clinic_pins do |t|
      t.references :account, null: false, foreign_key: true
      t.references :user, null: false, foreign_key: true
      t.string :agent_key, null: false
      t.string :title, null: false
      t.string :chart_type, null: false
      t.jsonb :series_names, null: false, default: []
      t.jsonb :queries, null: false, default: []
      t.timestamps
    end
  end
end
