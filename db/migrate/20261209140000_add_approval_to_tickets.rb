class AddApprovalToTickets < ActiveRecord::Migration[7.1]
  def change
    change_table :tickets, bulk: true do |t|
      t.integer :approval_status, default: 0, null: false
      t.references :approved_by, foreign_key: { to_table: :users, on_delete: :nullify }
      t.datetime :approval_decided_at
      t.text :rejection_reason
      t.text :original_problem
      t.text :original_expected
    end
    add_index :tickets, [:account_id, :approval_status]
  end
end
