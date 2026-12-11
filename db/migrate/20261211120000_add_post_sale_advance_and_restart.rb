class AddPostSaleAdvanceAndRestart < ActiveRecord::Migration[7.1]
  def change
    add_column :scheduled_messages, :advance_on_send, :boolean, default: false, null: false
    add_column :pipelines, :restart_on_won, :boolean, default: false, null: false
  end
end
