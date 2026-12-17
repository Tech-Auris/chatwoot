# Second barrier against double booking in the native Agenda: two open appointments of the same
# professional can't overlap. Agenda::BookingService already holds the professional's row while it
# checks, so this only fires for a write that skipped it. Walk-ins ("encaixe") overlap on purpose,
# and the appointments synced from an ERP (`erp_source_id`) or without a professional stay out.
class AddNativeAppointmentOverlapConstraint < ActiveRecord::Migration[7.1]
  def up
    enable_extension 'btree_gist'
    add_exclusion_constraint :appointments, 'professional_id WITH =, tsrange(scheduled_for, ends_at) WITH &&',
                             using: :gist, name: 'appointments_no_professional_overlap',
                             where: 'status IN (0, 1, 2) AND walk_in = false AND erp_source_id IS NULL ' \
                                    'AND professional_id IS NOT NULL AND scheduled_for IS NOT NULL AND ends_at IS NOT NULL'
  end

  def down
    remove_exclusion_constraint :appointments, name: 'appointments_no_professional_overlap'
  end
end
