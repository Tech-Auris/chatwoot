# The recurring card counted its overdue charge on the proposal
# (`sales_quotes.payment_overdue_since`); the delinquency ladder keeps it on the
# account. Accounts already counting move over before the column goes, so none
# of them leaves the count on deploy. An account the old job suspended comes
# back to `active` on payment, as it did before.
class MoveOverdueQuotesToBillingLadder < ActiveRecord::Migration[7.1]
  ACTIVE = 0
  SUSPENDED = 1

  def up
    overdue_quotes.each { |row| move(row) }
    remove_column :sales_quotes, :payment_overdue_since
  end

  def down
    add_column :sales_quotes, :payment_overdue_since, :datetime
  end

  private

  def overdue_quotes
    select_all(<<~SQL.squish).to_a
      SELECT q.id, q.account_id, q.payment_overdue_since, a.status,
             (SELECT e.event FROM sales_quote_events e
               WHERE e.sales_quote_id = q.id AND e.event IN ('account_suspended', 'account_reactivated')
               ORDER BY e.created_at DESC LIMIT 1) AS last_event,
             (SELECT MAX(e.created_at) FROM sales_quote_events e
               WHERE e.sales_quote_id = q.id AND e.event = 'account_suspended') AS suspended_at
      FROM sales_quotes q JOIN accounts a ON a.id = q.account_id
      WHERE q.payment_overdue_since IS NOT NULL AND a.billing_overdue_since IS NULL
    SQL
  end

  def move(row)
    suspended_by_job = row['status'] == SUSPENDED && row['last_event'] == 'account_suspended'
    attributes = {
      billing_overdue_since: row['payment_overdue_since'],
      status_before_billing: suspended_by_job ? ACTIVE : row['status'],
      billing_hold_status: row['status'],
      billing_suspended_at: (row['suspended_at'] if suspended_by_job)
    }
    execute(<<~SQL.squish)
      UPDATE accounts SET #{attributes.map { |column, value| "#{column} = #{connection.quote(value)}" }.join(', ')}
      WHERE id = #{row['account_id'].to_i}
    SQL
  end
end
