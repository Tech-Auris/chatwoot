# The name of the ERP item a clinic record is linked to (`integration_code`), kept to show the
# link when the ERP is out.
class AddIntegrationNameToClinicRecords < ActiveRecord::Migration[7.1]
  def change
    %i[clinic_units clinic_insurers clinic_insurance_plans clinic_procedures professionals].each do |table|
      add_column table, :integration_name, :string
    end
  end
end
