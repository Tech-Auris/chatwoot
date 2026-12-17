# When the clinic's manager finished the guided setup ("Concluir e abrir o painel"). Set once:
# the "Cadastro guiado" button of the clinic overview hides from then on.
class AddClinicOnboardingCompletionToAccounts < ActiveRecord::Migration[7.1]
  def change
    add_column :accounts, :clinic_onboarding_completed_at, :datetime
    add_column :accounts, :clinic_onboarding_completed_by_id, :bigint
  end
end
