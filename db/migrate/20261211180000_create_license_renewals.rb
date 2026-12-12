# The PIX billing period becomes the license period of every semiannual or
# annual customer who pays by hand (PIX, AsaaS card in instalments, boleto),
# with the public renewal page, the options the consultant releases, the
# negotiated amount, the payment opened on Inter / AsaaS / Stripe, the notices
# already sent and the cancellation.
class CreateLicenseRenewals < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    rename_table :pix_renewals, :license_renewals
    change_column_null :license_renewals, :sales_quote_id, true

    change_table :license_renewals, bulk: true do |t|
      t.string :payment_method
      t.string :public_token
      t.integer :amount_override
      t.string :override_reason
      t.datetime :boleto_enabled_at
      t.datetime :card_recurring_enabled_at
      t.string :inter_txid
      t.text :inter_pix_payload
      t.string :asaas_installment_id
      t.string :asaas_invoice_url
      t.string :stripe_checkout_session_id
      t.jsonb :reminders_sent, null: false, default: {}
      t.bigint :sales_contract_id
      t.datetime :cancelled_at
      t.string :cancel_reason
      t.datetime :terms_accepted_at
    end
    # The periods already open get their link too.
    up_only { execute 'UPDATE license_renewals SET public_token = md5(random()::text || id::text) WHERE public_token IS NULL' }
    add_index :license_renewals, :public_token, unique: true
    add_index :license_renewals, :inter_txid, unique: true, where: 'inter_txid IS NOT NULL'
    add_index :license_renewals, :asaas_installment_id

    add_column :sales_contract_templates, :requires_resign_on_renewal, :boolean, null: false, default: false

    change_column_null :sales_contracts, :sales_quote_id, true
    add_reference :sales_contracts, :account, foreign_key: { on_delete: :nullify }, index: true
    add_reference :sales_contracts, :license_renewal, foreign_key: { on_delete: :nullify }, index: true
  end
end
