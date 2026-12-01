class AddTagsToFlows < ActiveRecord::Migration[7.1]
  def change
    add_column :flows, :tags, :string, array: true, default: [], null: false
  end
end
