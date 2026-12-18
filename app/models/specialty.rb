# The account's catalog of specialties, filled as professionals get tagged, so "Dermato" and
# "Dermatologia" are picked from one list instead of being typed twice. `pending_review`: created by
# the manager in the guided setup, waiting for the Auris team to check the name.
class Specialty < ApplicationRecord
  include Clinic::ContextChangeNotifier
  belongs_to :account
  has_many :professional_specialties, dependent: :destroy

  validates :name, presence: true

  include Clinic::SearchIndexable
end
