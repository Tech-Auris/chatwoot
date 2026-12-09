# Retrospectiva 2026 is on for every account (features.yml already turns it on
# for new ones); the flag stays per account so it can be switched off in Super Admin.
class EnableRetrospective2026ForExistingAccounts < ActiveRecord::Migration[7.1]
  def up
    Account.find_in_batches(batch_size: 100) do |accounts|
      accounts.each do |account|
        account.enable_features('retrospective_2026')
        # An old account failing some newer validation must not stop the deploy.
        account.save!(validate: false)
      end
    end
  end

  def down; end
end
