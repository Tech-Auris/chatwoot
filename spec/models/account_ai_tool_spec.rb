require 'rails_helper'

RSpec.describe AccountAiTool do
  it "uses the clinic's own prompt, or else the catalog one" do
    tool = create(:account_ai_tool)
    expect(tool.prompt).to eq('Use to check the agenda.')

    tool.update!(prompt_override: 'Só para retornos.')
    expect(tool.prompt).to eq('Só para retornos.')
  end
end
