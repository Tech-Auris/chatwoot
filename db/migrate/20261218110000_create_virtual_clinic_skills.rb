class CreateVirtualClinicSkills < ActiveRecord::Migration[7.1]
  def change
    create_skills
    create_agent_skills
    create_audit_logs
  end

  private

  def create_skills
    create_table :virtual_clinic_skills do |t|
      t.references :account, foreign_key: true
      t.integer :origin, null: false, default: 0
      t.string :key, null: false
      t.string :name, null: false
      t.text :instructions
      t.jsonb :tool_keys, null: false, default: []
      t.integer :version, null: false, default: 1
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.references :updated_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.timestamps
    end
    add_index :virtual_clinic_skills, %i[account_id key], unique: true
  end

  def create_agent_skills
    create_table :virtual_clinic_agent_skills do |t|
      t.references :agent, null: false, foreign_key: { to_table: :virtual_clinic_agents, on_delete: :cascade }
      t.references :skill, null: false, foreign_key: { to_table: :virtual_clinic_skills, on_delete: :cascade }
      t.timestamps
    end
    add_index :virtual_clinic_agent_skills, %i[agent_id skill_id], unique: true
  end

  def create_audit_logs
    create_table :virtual_clinic_audit_logs do |t|
      t.references :account, null: false, foreign_key: true, index: false
      t.references :user, foreign_key: { on_delete: :nullify }
      t.string :agent_key
      t.string :action, null: false
      t.string :subject_type
      t.bigint :subject_id
      t.jsonb :details, null: false, default: {}
      t.boolean :refused, null: false, default: false
      t.datetime :created_at, null: false
    end
    add_index :virtual_clinic_audit_logs, %i[account_id created_at]
  end
end
