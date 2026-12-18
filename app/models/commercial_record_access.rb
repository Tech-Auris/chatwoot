# One read of the hiring records by the legal, sales or finance team (see
# Api::V1::AurisAdmin::ContractingRecordsController). Kept apart from
# ActivityLog on purpose: that one is shown to the clinic's administrator and
# pruned after 12 months. Never stores the answer nor the search term, which
# may be a CPF.
class CommercialRecordAccess < ApplicationRecord
  validates :user_id, :action, presence: true

  before_update { raise ActiveRecord::ReadOnlyRecord }
  before_destroy { raise ActiveRecord::ReadOnlyRecord }
end
