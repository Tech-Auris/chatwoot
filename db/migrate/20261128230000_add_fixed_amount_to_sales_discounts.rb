class AddFixedAmountToSalesDiscounts < ActiveRecord::Migration[7.1]
  def change
    add_column :sales_discounts, :kind, :string, null: false, default: 'percent'
    add_column :sales_discounts, :amount_cents, :integer
    change_column_null :sales_discounts, :percent, true
  end
end
