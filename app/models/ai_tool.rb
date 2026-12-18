# Global catalog of the tools the secretary AI may use (the Dashboard `ferramenta` table), kept by
# the Auris team in Super Admin. `default_prompt` is how the AI uses it (interno_texto_prompt) and
# `absence_phrase` what the AI says when the clinic does not have it (frase_ausencia).
class AiTool < ApplicationRecord
  has_many :account_ai_tools, dependent: :restrict_with_error

  validates :key, presence: true, uniqueness: true
  validates :name, presence: true

  scope :active, -> { where(active: true) }
end
