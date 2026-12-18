class AddMedicalRecordFieldsToPatients < ActiveRecord::Migration[7.1]
  def change
    change_table :patients, bulk: true do |t|
      t.integer :record_number
      t.integer :sex
      t.string :social_name
      t.string :zip_code
      t.string :street
      t.string :address_number
      t.string :complement
      t.string :neighborhood
      t.string :city
      t.string :state
      t.text :alerts
    end
    add_index :patients, %i[account_id record_number], unique: true, where: 'record_number IS NOT NULL'
  end
end
