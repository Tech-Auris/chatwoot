require 'administrate/field/base'

# The clinic's AI assistant (AccountAiProfile) and its tools (AccountAiTool) on the Super Admin
# account page, with links to edit or add them.
class AccountAiAssistantField < Administrate::Field::Base
  def account
    resource
  end

  def profile
    account.account_ai_profile
  end

  def tools
    account.account_ai_tools.includes(:ai_tool).order('ai_tools.name')
  end
end
