# Grupo B of the Supabase `cliente` migration: the clinic's integration key.
# n8n builds the dashboard cache key with it and the Dashboard matches
# `clinica.guid_integracao` against it, so it keeps the `cliente` column name.
class AddGuidToAccounts < ActiveRecord::Migration[7.1]
  def change
    add_column :accounts, :guid, :string
    add_index :accounts, :guid, unique: true
  end
end
