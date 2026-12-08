# A scheduled raise of the monthly plan (Super Admin → Financeiro → Reajuste do
# mensal): one row per raise and one item per subscription it touches, holding
# what that customer pays today and will pay from `effective_on`.
class CreatePriceAdjustments < ActiveRecord::Migration[7.1]
  def change
    create_adjustments
    create_items
  end

  private

  def create_adjustments
    create_table :price_adjustments do |t|
      t.string :stripe_product_id, null: false
      t.string :product_name
      t.integer :old_unit_amount, null: false
      t.integer :new_unit_amount, null: false
      t.string :currency, null: false, default: 'brl'
      t.date :effective_on, null: false
      t.date :notify_on, null: false
      t.integer :status, null: false, default: 0
      t.references :created_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :notified_at
      t.datetime :applied_at
      t.datetime :cancelled_at
      t.timestamps
    end
    add_index :price_adjustments, [:status, :notify_on]
  end

  def create_items
    create_table :price_adjustment_items do |t|
      t.references :price_adjustment, null: false, foreign_key: { on_delete: :cascade }
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.string :stripe_subscription_id, null: false
      t.string :stripe_subscription_item_id
      t.integer :quantity, null: false, default: 1
      t.integer :old_amount, null: false
      t.integer :new_amount
      t.date :first_invoice_on
      t.integer :status, null: false, default: 0
      t.datetime :emailed_at
      t.jsonb :recipients, null: false, default: []
      t.datetime :applied_at
      t.string :error
      t.timestamps
    end
  end
end
