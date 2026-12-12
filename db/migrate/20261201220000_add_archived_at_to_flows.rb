class AddArchivedAtToFlows < ActiveRecord::Migration[7.1]
  def change
    add_column :flows, :archived_at, :datetime
  end
end
