# The "ERP" menu became "Gestão" (Gestão → Agenda); its per-account release
# follows the new name.
class RenameErpMenuEnabledToManagementMenuEnabled < ActiveRecord::Migration[7.1]
  def change
    rename_column :accounts, :erp_menu_enabled, :management_menu_enabled
  end
end
