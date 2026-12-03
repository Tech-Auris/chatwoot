# Every account gets its editable "Gerente" and "Atendente" default profiles. They start with no
# choices of their own, so nobody gains or loses access.
class AddDefaultToAccessProfiles < ActiveRecord::Migration[7.1]
  def up
    add_column :access_profiles, :default, :boolean, default: false, null: false
    add_index :access_profiles, [:account_id, :base_role], unique: true, where: '"default"',
                                                           name: 'index_access_profiles_on_account_id_and_base_role_default'
    AccessProfile.reset_column_information
    Account.find_each { |account| AccessProfile.ensure_defaults!(account) }
  end

  def down
    remove_index :access_profiles, name: 'index_access_profiles_on_account_id_and_base_role_default'
    remove_column :access_profiles, :default
  end
end
