class AddAutoPauseToFlows < ActiveRecord::Migration[7.1]
  def change
    add_column :flows, :auto_paused_at, :datetime
    add_column :flows, :auto_paused_reason, :string
  end
end
