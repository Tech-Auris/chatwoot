class AddMfaRequiredSinceToUsers < ActiveRecord::Migration[7.1]
  # Starts the 7-day setup window of everyone who is already an administrator at deploy time.
  def up
    add_column :users, :mfa_required_since, :datetime

    execute <<~SQL.squish
      UPDATE users SET mfa_required_since = (NOW() AT TIME ZONE 'utc')
      WHERE otp_required_for_login = FALSE
        AND (type = 'SuperAdmin' OR id IN (SELECT user_id FROM account_users WHERE role = 1))
    SQL
  end

  def down
    remove_column :users, :mfa_required_since
  end
end
