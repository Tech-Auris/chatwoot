class ProfessionalSpecialty < ApplicationRecord
  include Clinic::ContextChangeNotifier
  belongs_to :professional
  belongs_to :specialty

  include Clinic::SearchIndexable
end
