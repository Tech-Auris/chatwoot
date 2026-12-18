class AddHolderNameToPatientInsurances < ActiveRecord::Migration[7.1]
  def change
    add_column :patient_insurances, :holder_name, :string
  end
end
