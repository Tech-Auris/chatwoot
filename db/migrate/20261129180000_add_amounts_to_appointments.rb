# Valor esperado (no agendamento) e valor realizado (no comparecimento) of
# each appointment, and the appointment each funnel stage change refers to,
# so reports and conversion events read the value of that cycle.
class AddAmountsToAppointments < ActiveRecord::Migration[7.1]
  def up
    change_table :appointments, bulk: true do |t|
      t.integer :expected_amount_cents
      t.integer :realized_amount_cents
      t.boolean :realized_amount_manual, default: false, null: false
    end
    add_column :funnel_stage_changes, :appointment_id, :bigint
    add_index :funnel_stage_changes, :appointment_id, where: 'appointment_id IS NOT NULL'

    backfill_realized_amounts
    backfill_revenue_settings
  end

  def down
    remove_index :funnel_stage_changes, :appointment_id
    remove_column :funnel_stage_changes, :appointment_id
    change_table :appointments, bulk: true do |t|
      t.remove :expected_amount_cents, :realized_amount_cents, :realized_amount_manual
    end
  end

  private

  # Attended appointments already carry the procedures n8n sent with their price.
  def backfill_realized_amounts
    execute <<~SQL.squish
      UPDATE appointments
      SET realized_amount_cents = totals.amount
      FROM (
        SELECT appointment_id, SUM(amount_paid_cents) AS amount
        FROM appointment_procedures
        WHERE amount_paid_cents IS NOT NULL
        GROUP BY appointment_id
      ) totals
      WHERE totals.appointment_id = appointments.id AND appointments.status = 3
    SQL
  end

  # Accounts with an average ticket keep today's behaviour: revenue on, only
  # the estimate shown, no value asked when moving a card.
  def backfill_revenue_settings
    execute <<~SQL.squish
      UPDATE accounts
      SET settings = COALESCE(settings, '{}'::jsonb) || jsonb_build_object(
        'revenue_tracking_enabled', true,
        'revenue_estimate_enabled', true,
        'ask_expected_amount', false,
        'ask_realized_amount', false
      )
      WHERE average_ticket > 0
    SQL
  end
end
