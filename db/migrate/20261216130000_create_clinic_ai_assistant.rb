class CreateClinicAiAssistant < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/MethodLength
    create_table :account_ai_profiles do |t|
      t.references :account, null: false, index: { unique: true }, foreign_key: { on_delete: :cascade }
      t.string :assistant_name
      t.string :assistant_role
      t.text :objective
      t.text :scope
      t.text :restrictions, array: true, default: [], null: false
      t.text :writing_style
      t.text :human_escalation
      t.string :languages, array: true, default: ['pt-BR'], null: false
      t.timestamps
    end

    create_table :ai_tools do |t|
      t.string :key, null: false, index: { unique: true }
      t.string :name, null: false
      t.text :default_prompt
      t.text :absence_phrase
      t.boolean :active, default: true, null: false
      t.timestamps
    end

    create_table :account_ai_tools do |t|
      t.references :account, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :ai_tool, null: false, foreign_key: true
      t.boolean :enabled, default: true, null: false
      t.text :prompt_override
      t.timestamps
    end
    add_index :account_ai_tools, %i[account_id ai_tool_id], unique: true
  end
end
