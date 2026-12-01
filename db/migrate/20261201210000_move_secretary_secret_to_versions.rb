class MoveSecretarySecretToVersions < ActiveRecord::Migration[7.1]
  def up
    add_column :secretary_versions, :secret, :string
    SecretaryVersion.reset_column_information
    SecretaryVersion.find_each(&:regenerate_secret)
    remove_column :account_secretaries, :secret
  end

  def down
    add_column :account_secretaries, :secret, :string
    remove_column :secretary_versions, :secret
  end
end
