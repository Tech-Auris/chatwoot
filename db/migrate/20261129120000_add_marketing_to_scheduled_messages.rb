class AddMarketingToScheduledMessages < ActiveRecord::Migration[7.1]
  def change
    add_column :scheduled_messages, :marketing, :boolean, default: false, null: false
  end
end
