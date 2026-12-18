class AddBillingLadderTrackToAccounts < ActiveRecord::Migration[7.1]
  def change
    add_column :accounts, :billing_ladder_track, :string
  end
end
