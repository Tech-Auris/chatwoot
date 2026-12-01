class AddConversationsAccountStatusLastActivityIndex < ActiveRecord::Migration[7.1]
  disable_ddl_transaction!

  # Both indexes already exist in production (created by hand), hence if_not_exists.
  def up
    # The conversation list (default sort: last activity) reads the open
    # conversations of an account ordered by last_activity_at. Without this
    # index Postgres read and sorted every open conversation of the account
    # (tens of thousands on large ones) to return a page of 25.
    add_index :conversations, [:account_id, :status, :last_activity_at],
              name: 'index_conversations_on_account_status_last_activity',
              order: { last_activity_at: :desc },
              algorithm: :concurrently,
              if_not_exists: true

    # The Início page reads the leads of an account in a period.
    add_index :conversations, [:account_id, :created_at, :id],
              name: 'idx_conversations_account_created_id',
              algorithm: :concurrently,
              if_not_exists: true
  end

  def down
    remove_index :conversations, name: 'idx_conversations_account_created_id', algorithm: :concurrently, if_exists: true
    remove_index :conversations, name: 'index_conversations_on_account_status_last_activity', algorithm: :concurrently, if_exists: true
  end
end
