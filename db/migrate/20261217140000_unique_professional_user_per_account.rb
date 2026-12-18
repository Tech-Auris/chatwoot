# The professional login: a user is the professional of a single record in the account.
class UniqueProfessionalUserPerAccount < ActiveRecord::Migration[7.1]
  def change
    remove_index :professionals, :user_id
    add_index :professionals, %i[account_id user_id], unique: true, where: 'user_id IS NOT NULL'
  end
end
