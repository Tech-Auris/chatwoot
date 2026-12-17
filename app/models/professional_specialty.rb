class ProfessionalSpecialty < ApplicationRecord
  belongs_to :professional
  belongs_to :specialty

  include Clinic::SearchIndexable
end
