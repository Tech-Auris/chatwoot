# Fixed values of an account that every flow reads as {{vars.<key>}} (Flows::Text).
# Flows only read them; they change only on the "Variáveis" tab of the Fluxos screen.
class FlowVariable < ApplicationRecord
  KEY_FORMAT = /\A[A-Za-z_][A-Za-z0-9_]*\z/

  belongs_to :account

  validates :key, presence: true, length: { maximum: 100 }, format: { with: KEY_FORMAT },
                  uniqueness: { scope: :account_id, case_sensitive: true }
  validates :value, length: { maximum: 10_000 }

  def as_json_payload
    { id: id, key: key, value: value, created_at: created_at.to_i, updated_at: updated_at.to_i }
  end
end
