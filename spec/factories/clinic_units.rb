FactoryBot.define do
  factory :clinic_unit do
    account
    sequence(:name) { |n| "Unidade #{n}" }
  end
end
