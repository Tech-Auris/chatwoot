class AddEligibleUserIdsToAiAssignmentAttempts < ActiveRecord::Migration[7.1]
  def change
    # NULL on the attempts recorded before this column existed.
    add_column :ai_assignment_attempts, :eligible_user_ids, :bigint, array: true
  end
end
