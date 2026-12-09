class AddBillingDelinquencyToAccounts < ActiveRecord::Migration[7.1]
  def change
    change_table :accounts, bulk: true do |t|
      t.datetime :billing_overdue_since
      t.string :billing_invoice_url
      t.integer :status_before_billing
      t.integer :billing_hold_status
      t.datetime :billing_suspended_at
    end
    add_index :accounts, :billing_overdue_since, where: 'billing_overdue_since IS NOT NULL'

    create_table :account_billing_events do |t|
      t.references :account, null: false, foreign_key: true, index: false
      t.references :sales_quote, index: false
      t.string :event, null: false
      t.jsonb :metadata, null: false, default: {}
      t.datetime :created_at, null: false
    end
    add_index :account_billing_events, %i[account_id created_at]
  end
end
