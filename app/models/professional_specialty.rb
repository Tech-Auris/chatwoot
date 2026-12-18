class ProfessionalSpecialty < ApplicationRecord
  include Clinic::ContextChangeNotifier
  belongs_to :professional
  belongs_to :specialty
end
