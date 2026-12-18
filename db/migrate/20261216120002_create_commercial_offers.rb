# The offers the commercial team builds for existing customers (add-ons,
# setup and/or the renewal on another cycle, with discounts), the upgrade
# orders an offer turns into once paid, and the cycle of a license period
# when it differs from the subscription's.
class CreateCommercialOffers < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    create_table :commercial_offers do |t|
      t.references :account, null: false, foreign_key: true
      t.references :created_by, foreign_key: { to_table: :users }
      t.string :public_token, null: false
      t.string :status, null: false, default: 'sent'
      t.datetime :expires_at, null: false
      t.jsonb :items, null: false, default: []
      t.jsonb :blocks, null: false, default: {}
      t.integer :amount, null: false, default: 0
      t.integer :pix_amount, null: false, default: 0
      t.integer :max_installments, null: false, default: 1
      t.string :payment_method
      t.integer :installments, null: false, default: 1
      t.integer :charge_amount
      t.string :inter_txid
      t.text :inter_pix_payload
      t.string :asaas_installment_id
      t.string :asaas_invoice_url
      t.string :paid_via
      t.datetime :terms_accepted_at
      t.datetime :paid_at
      t.timestamps
    end
    add_index :commercial_offers, :public_token, unique: true
    add_index :commercial_offers, :inter_txid, unique: true, where: 'inter_txid IS NOT NULL'
    add_index :commercial_offers, :asaas_installment_id
    add_index :commercial_offers, [:status, :expires_at]

    add_reference :upgrade_orders, :commercial_offer, foreign_key: true
    add_column :license_renewals, :billing_cycle, :string
  end
end
