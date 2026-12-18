# Who the clinic's secretary AI is: one per account. It replaces the assistant fields of the
# Dashboard `clinica` table, which n8n turns into the prompt's Identity block
# ("Você é {nome}, {função} da {clínica}"…): nome_assistente → assistant_name,
# funcao_assistente → assistant_role, objetivo_assistente → objective, escopo → scope,
# restricoes → restrictions, estilo_escrita → writing_style, escalacao_humana → human_escalation,
# idiomas → languages. Only the Auris team edits it (Super Admin); the clinic sees it read-only.
#
# Not to be confused with `settings.ai_config.prompt_identity`, an older text no flow reads.
class AccountAiProfile < ApplicationRecord
  include Clinic::ContextChangeNotifier
  include Auditable

  auditable account: :account_id, label: ->(profile) { profile.assistant_name }

  belongs_to :account

  validates :account_id, uniqueness: true
  validates :languages, presence: true

  # Super Admin types one restriction per line ("NUNCA…" / "SEMPRE…").
  def restrictions_text
    restrictions.join("\n")
  end

  def restrictions_text=(text)
    self.restrictions = text.to_s.lines.map(&:strip).compact_blank
  end

  # Comma-separated in Super Admin: "pt-BR, en".
  def languages_text
    languages.join(', ')
  end

  def languages_text=(text)
    self.languages = text.to_s.split(',').map(&:strip).compact_blank
  end
end
