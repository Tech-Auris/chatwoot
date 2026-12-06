FactoryBot.define do
  factory :patient do
    account
    sequence(:name) { |n| "Paciente #{n}" }
  end
end
