# A catalog tool (AiTool) turned on or off for a clinic, with an optional prompt of its own that
# replaces the default one (the Dashboard `clinica_ferramenta`).
class AccountAiTool < ApplicationRecord
  include Clinic::ContextChangeNotifier
  include Auditable

  auditable account: :account_id, label: ->(tool) { tool.ai_tool.name }

  belongs_to :account
  belongs_to :ai_tool

  validates :ai_tool_id, uniqueness: { scope: :account_id }

  def prompt
    prompt_override.presence || ai_tool.default_prompt
  end
end
