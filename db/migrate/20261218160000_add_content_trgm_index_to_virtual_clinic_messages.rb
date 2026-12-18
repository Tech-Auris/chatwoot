class AddContentTrgmIndexToVirtualClinicMessages < ActiveRecord::Migration[7.1]
  disable_ddl_transaction!

  def change
    add_index :virtual_clinic_messages, :content, using: :gin, opclass: :gin_trgm_ops, algorithm: :concurrently,
                                                  name: 'index_virtual_clinic_messages_on_content_trgm'
  end
end
