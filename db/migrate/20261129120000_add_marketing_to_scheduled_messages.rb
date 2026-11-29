class AddMarketingToScheduledMessages < ActiveRecord::Migration[7.1]
  def change
    add_column :scheduled_messages, :marketing, :boolean, default: false, null: false
    add_reference :scheduled_messages, :watched_stage, polymorphic: true, index: false
  end
end
