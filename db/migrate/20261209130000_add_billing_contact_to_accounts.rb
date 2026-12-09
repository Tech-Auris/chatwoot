class AddBillingContactToAccounts < ActiveRecord::Migration[7.1]
  def change
    change_table :accounts, bulk: true do |t|
      t.string :billing_contact_name
      t.string :billing_contact_phone
      t.string :billing_contact_email
    end
  end
end
