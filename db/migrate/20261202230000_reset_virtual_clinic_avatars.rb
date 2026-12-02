# Everyone makes their Clínica virtual avatar again on their next visit,
# now that the first visit asks for it (only used internally so far).
class ResetVirtualClinicAvatars < ActiveRecord::Migration[7.1]
  def up
    execute <<~SQL.squish
      UPDATE users SET ui_settings = ui_settings - 'virtual_clinic_avatar'
      WHERE ui_settings ? 'virtual_clinic_avatar'
    SQL
  end

  def down; end
end
