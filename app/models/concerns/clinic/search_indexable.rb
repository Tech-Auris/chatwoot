# Keeps the clinic's search index (ClinicSearchEntry) in step with the base layer: any change to a
# clinic record schedules a debounced rebuild of the account's index after the commit. The account
# is read inside the transaction, while the parents of a destroyed record still exist.
module Clinic::SearchIndexable
  extend ActiveSupport::Concern

  included do
    after_save :remember_clinic_search_account
    after_destroy :remember_clinic_search_account
    after_commit -> { Clinic::ReindexAccountJob.schedule(@clinic_search_account_id) }
  end

  private

  def remember_clinic_search_account
    @clinic_search_account_id = clinic_search_account_id
  end

  def clinic_search_account_id
    return auditable_account_id if self.class.try(:auditable_options)

    try(:account_id) || (try(:professional) || try(:professional_unit)&.professional)&.account_id
  end
end
