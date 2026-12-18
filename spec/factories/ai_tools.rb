FactoryBot.define do
  factory :ai_tool do
    sequence(:key) { |n| "tool_#{n}" }
    sequence(:name) { |n| "Tool #{n}" }
    default_prompt { 'Use to check the agenda.' }
  end

  factory :account_ai_tool do
    account
    ai_tool
  end

  factory :account_ai_profile do
    account
    assistant_name { 'Clara' }
    assistant_role { 'secretária' }
  end
end
