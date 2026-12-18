# Who read the hiring records (terms acceptances, contracts, billing) of an
# account or proposal, through the MCP tools of the legal, sales and finance
# teams. Insert-only: the application never edits or deletes a row. No foreign
# keys, so the trail outlives the account, the proposal or the person.
class CreateCommercialRecordAccesses < ActiveRecord::Migration[7.1]
  def change
    create_table :commercial_record_accesses do |t|
      t.bigint :user_id, null: false
      t.string :role
      t.string :action, null: false
      t.bigint :account_id
      t.bigint :sales_quote_id
      t.string :record_type
      t.bigint :record_id
      t.string :ip_address
      t.datetime :created_at, null: false
    end

    add_index :commercial_record_accesses, %i[user_id created_at], name: 'index_commercial_record_accesses_on_user'
    add_index :commercial_record_accesses, %i[account_id created_at], name: 'index_commercial_record_accesses_on_account'
    add_index :commercial_record_accesses, %i[sales_quote_id created_at], name: 'index_commercial_record_accesses_on_quote'
  end
end
