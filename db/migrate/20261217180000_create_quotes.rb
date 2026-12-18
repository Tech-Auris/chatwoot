class CreateQuotes < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    create_table :quotes do |t|
      t.references :account, null: false, index: false
      t.references :clinic_unit, null: false, index: true
      t.references :patient, null: false, index: true
      t.references :conversation, index: true
      t.references :professional, index: true
      t.integer :number, null: false
      t.integer :status, null: false, default: 0
      t.date :valid_until, null: false
      t.integer :subtotal_cents, null: false, default: 0
      t.string :discount_kind, null: false, default: 'amount'
      t.decimal :discount_percent, precision: 5, scale: 2
      t.integer :discount_cents, null: false, default: 0
      t.integer :total_cents, null: false, default: 0
      t.integer :installments_count, null: false, default: 1
      t.string :suggested_method
      t.string :public_token, null: false
      t.datetime :sent_at
      t.datetime :viewed_at
      t.datetime :approved_at
      t.integer :approved_via
      t.references :approved_by, index: false
      t.datetime :executed_at
      t.text :notes
      t.timestamps
    end
    add_index :quotes, [:account_id, :number], unique: true
    add_index :quotes, :public_token, unique: true
    add_index :quotes, [:status, :valid_until]

    create_table :quote_items do |t|
      t.references :quote, null: false, index: true
      t.references :clinic_procedure, index: true
      t.string :name, null: false
      t.integer :quantity, null: false, default: 1
      t.integer :unit_amount_cents, null: false, default: 0
      t.integer :total_cents, null: false, default: 0
      t.timestamps
    end

    create_table :quote_events do |t|
      t.references :quote, null: false, index: true
      t.string :event, null: false
      t.references :actor, polymorphic: true, index: false
      t.jsonb :metadata, null: false, default: {}
      t.timestamps
    end
  end
end
