# Global catalog of procedure category types (Consultas, Exames de Imagem…), the Dashboard
# `categoria` table, kept by the Auris team in Super Admin. Seeded with the Dashboard's 15 types.
class ProcedureCategoryKind < ApplicationRecord
  has_many :clinic_procedure_categories, dependent: :restrict_with_error

  validates :key, presence: true, uniqueness: true
  validates :name, presence: true

  scope :active, -> { where(active: true) }
end
