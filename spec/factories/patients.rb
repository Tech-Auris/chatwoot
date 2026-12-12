FactoryBot.define do
  factory :patient do
    account
    sequence(:full_name) { |n| "Paciente #{n}" }
  end
end
