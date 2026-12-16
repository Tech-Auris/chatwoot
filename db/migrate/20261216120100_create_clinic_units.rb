class CreateClinicUnits < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    create_table :clinic_units do |t| # rubocop:disable Metrics/BlockLength
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.string :email
      t.string :zip_code
      t.string :street
      t.string :number
      t.string :complement
      t.string :neighborhood
      t.string :city
      t.string :state
      t.string :maps_url
      t.string :references, array: true, default: [], null: false
      t.string :instagram_url
      t.string :website_url
      t.jsonb :phones, default: [], null: false
      t.boolean :telemedicine, default: false, null: false

      t.string :other_scope_items, array: true, default: [], null: false
      t.string :not_performed, array: true, default: [], null: false
      t.string :not_performed_state, default: 'unset', null: false
      t.jsonb :infrastructure, default: {}, null: false
      t.jsonb :other_facilities, default: [], null: false

      t.integer :arrival_advance_minutes
      t.integer :min_booking_notice_minutes
      t.integer :late_tolerance_minutes
      t.string :required_booking_fields, array: true, default: [], null: false
      t.string :custom_booking_fields, array: true, default: [], null: false
      t.text :critical_rules, array: true, default: [], null: false
      t.text :specific_rules, array: true, default: [], null: false
      t.text :rescheduling_rules, array: true, default: [], null: false
      t.string :rescheduling_policy_state, default: 'unset', null: false
      t.text :cancellation_rules, array: true, default: [], null: false
      t.string :cancellation_policy_state, default: 'unset', null: false
      t.text :no_show_rules, array: true, default: [], null: false
      t.string :no_show_policy_state, default: 'unset', null: false
      t.text :patient_guidance, array: true, default: [], null: false

      t.string :timezone, default: 'America/Sao_Paulo', null: false
      t.string :integration_code
      t.string :legacy_id
      t.boolean :active, default: true, null: false
      t.timestamps
    end
    add_index :clinic_units, %i[account_id legacy_id], unique: true, where: 'legacy_id IS NOT NULL'

    create_table :clinic_unit_differentials do |t|
      t.references :clinic_unit, null: false, foreign_key: { on_delete: :cascade }
      t.string :category, null: false
      t.string :text, null: false
      t.integer :position, default: 0, null: false
      t.timestamps
    end

    create_table :clinic_unit_business_hours do |t|
      t.references :clinic_unit, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.integer :weekday, null: false
      t.boolean :active, default: false, null: false
      t.time :opens_at
      t.time :closes_at
      t.string :note
      t.timestamps
    end
    add_index :clinic_unit_business_hours, %i[clinic_unit_id weekday], unique: true
  end
end
