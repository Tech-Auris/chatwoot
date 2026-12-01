class AddSensitiveToCustomAttributeDefinitions < ActiveRecord::Migration[7.1]
  def change
    add_column :custom_attribute_definitions, :sensitive, :boolean, null: false, default: false
  end
end
