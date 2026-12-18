# The native Agenda as an ERP: an account that schedules in the Auris agenda points at it, so the
# Agenda Agent routes on `integration_type` (the erp_sources id) like for any other ERP, and the
# n8n sync blocks (funnel move, conversations/:id/appointments) refuse the booking it already did.
# Rails finds it by name (ErpSource::NATIVE_NAME); id 19 is the next free integration_type id.
class AddNativeErpSource < ActiveRecord::Migration[7.1]
  def up
    execute <<~SQL.squish
      INSERT INTO erp_sources (id, name, active, fields, created_at, updated_at)
      VALUES (19, 'ERP Auris', true, '[]'::jsonb, NOW(), NOW()) ON CONFLICT DO NOTHING
    SQL
  end

  def down
    execute("DELETE FROM erp_sources WHERE name = 'ERP Auris' AND NOT EXISTS (SELECT 1 FROM accounts WHERE erp_source_id = erp_sources.id)")
  end
end
