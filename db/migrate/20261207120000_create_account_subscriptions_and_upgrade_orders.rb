class CreateAccountSubscriptionsAndUpgradeOrders < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    create_table :account_subscriptions do |t|
      t.references :account, null: false, foreign_key: true, index: { unique: true }
      t.references :sales_quote, foreign_key: { on_delete: :nullify }
      t.string :billing_cycle, null: false
      t.string :payment_method, null: false
      t.date :cycle_started_on, null: false
      t.string :stripe_subscription_id
      t.timestamps
    end

    create_table :account_subscription_items do |t|
      t.references :account_subscription, null: false, foreign_key: true
      t.string :stripe_product_id
      t.string :stripe_price_id
      t.string :name, null: false
      t.string :kind, null: false, default: 'plan'
      t.integer :quantity, null: false, default: 1
      t.integer :unit_amount, null: false, default: 0
      t.timestamps
    end

    create_table :upgrade_orders do |t|
      t.references :account, null: false, foreign_key: true
      t.references :user, foreign_key: { on_delete: :nullify }
      t.string :kind, null: false
      t.jsonb :items, null: false, default: []
      t.integer :months_remaining
      t.integer :amount, null: false
      t.decimal :pix_discount_percent, precision: 5, scale: 2, null: false, default: 0
      t.integer :charge_amount, null: false
      t.string :payment_method, null: false
      t.integer :installments, null: false, default: 1
      t.string :status, null: false, default: 'pending'
      t.string :inter_txid, index: { unique: true, where: 'inter_txid IS NOT NULL' }
      t.text :inter_pix_payload
      t.string :asaas_installment_id, index: true
      t.string :asaas_invoice_url
      t.string :stripe_invoice_id
      t.string :clickup_task_id
      t.datetime :paid_at
      t.timestamps
    end
    add_index :upgrade_orders, [:status, :created_at]
  end
end
