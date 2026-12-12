class CreateFlowFolders < ActiveRecord::Migration[7.1]
  def change
    create_table :flow_folders do |t|
      t.references :account, null: false, index: true
      t.references :parent, null: true, index: true
      t.string :name, null: false
      t.timestamps
    end
    add_reference :flows, :folder, null: true, index: true
  end
end
