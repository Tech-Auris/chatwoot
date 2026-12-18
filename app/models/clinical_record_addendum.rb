# A correction to a finalized medical record entry, with author and date. Addenda are immutable too.
# The text is encrypted like the record's content and stays out of the change history.
class ClinicalRecordAddendum < ApplicationRecord
  include Auditable

  auditable on: %i[create], filtered: %i[content], label: lambda { |addendum|
    "#{addendum.clinical_record.title} · #{addendum.clinical_record.patient.display_name}"
  }

  belongs_to :account
  belongs_to :clinical_record
  belongs_to :professional

  encrypts :content if Chatwoot.encryption_configured?

  validates :content, presence: true
  validate :record_finalized, on: :create

  def readonly?
    super || persisted?
  end

  private

  def record_finalized
    errors.add(:clinical_record, :invalid) unless clinical_record&.finalized?
  end
end
