class AddClinicPlanFlagsToAccounts < ActiveRecord::Migration[7.1]
  def change
    add_column :accounts, :internal_onboarding_migrated, :boolean, default: false, null: false
    add_column :accounts, :erp_enabled, :boolean, default: false, null: false
  end
end
