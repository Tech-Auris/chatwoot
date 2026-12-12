class AddTokenAiShutoff < ActiveRecord::Migration[7.1]
  def change
    add_account_columns
    create_token_invoices
  end

  private

  def add_account_columns
    change_table :accounts, bulk: true do |t|
      t.integer :token_payment_method, null: false, default: 0
      t.string :token_payment_method_id
      t.datetime :token_payment_missing_since
      t.string :billing_ai_hold_reasons, array: true, null: false, default: []
    end
  end

  def create_token_invoices
    create_table :token_invoices do |t|
      t.references :account, null: false, foreign_key: true
      t.string :stripe_invoice_id, null: false, index: { unique: true }
      t.string :period, null: false
      t.integer :amount, null: false, default: 0
      t.jsonb :items, null: false, default: []
      t.date :due_on, null: false
      t.integer :status, null: false, default: 0, index: true
      t.string :hosted_invoice_url
      t.string :asaas_payment_id, index: { where: 'asaas_payment_id IS NOT NULL' }
      t.string :boleto_url
      t.datetime :charge_attempted_at
      t.datetime :issued_notice_at
      t.datetime :overdue_notice_at
      t.datetime :ai_off_at
      t.datetime :paid_at
      t.timestamps
    end
  end
end
