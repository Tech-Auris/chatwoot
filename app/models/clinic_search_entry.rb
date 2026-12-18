# One entry of the clinic's hybrid search index (unit, professional per unit, specialty, procedure,
# insurer, or the aggregated price of a procedure in a unit). `texto` is the only text: it feeds the
# lexical, trigram and vector searches and is what the AI receives. IDs and integration codes live
# in `refs`, never in the text. Rebuilt by Clinic::SearchIndexer; see Clinic::HybridSearch.
class ClinicSearchEntry < ApplicationRecord
  ENTITY_TYPES = %w[unidade profissional especialidade procedimento convenio ppcp_preco].freeze

  belongs_to :account
  belongs_to :clinic_unit, optional: true

  has_neighbors :embedding

  validates :entity_type, inclusion: { in: ENTITY_TYPES }
  validates :titulo, :texto, :content_digest, presence: true

  scope :pending_embedding, -> { where(embedded_digest: nil).or(where('embedded_digest <> content_digest')) }

  def self.digest(titulo, texto)
    Digest::SHA256.hexdigest("#{titulo}\n#{texto}")
  end
end
