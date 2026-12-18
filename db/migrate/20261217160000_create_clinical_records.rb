class CreateClinicalRecords < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    create_table :clinical_form_templates do |t|
      t.references :account, null: false, index: true
      t.string :name, null: false
      t.string :kind, null: false
      t.jsonb :fields, null: false, default: []
      t.text :body
      t.boolean :active, null: false, default: true
      t.timestamps
    end

    create_table :clinical_records do |t|
      t.references :account, null: false, index: true
      t.references :patient, null: false, index: true
      t.references :professional, null: false, index: true
      t.references :appointment, index: true
      t.references :clinical_form_template, index: true
      t.string :kind, null: false
      t.string :title, null: false
      t.jsonb :fields, null: false, default: []
      t.text :content
      t.integer :status, null: false, default: 0
      t.datetime :finalized_at
      t.timestamps
    end

    create_table :clinical_record_addenda do |t|
      t.references :account, null: false, index: true
      t.references :clinical_record, null: false, index: true
      t.references :professional, null: false, index: true
      t.text :content, null: false
      t.timestamps
    end

    add_column :professionals, :sees_all_medical_records, :boolean, null: false, default: false
  end
end
