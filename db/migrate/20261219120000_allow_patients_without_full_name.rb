# The AI no longer records the WhatsApp profile name as the patient's name: a patient created from a
# contact can wait without a name until the person tells it (bug 17th71ze61f).
class AllowPatientsWithoutFullName < ActiveRecord::Migration[7.1]
  def change
    change_column_null :patients, :full_name, true
  end
end
