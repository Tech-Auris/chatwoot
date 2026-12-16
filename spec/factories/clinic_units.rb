FactoryBot.define do
  factory :clinic_unit do
    account
    sequence(:name) { |n| "Unidade #{n}" }
  end
end

FactoryBot.define do
  factory :clinic_insurer do
    clinic_unit
    sequence(:name) { |n| "Convênio #{n}" }
  end

  factory :clinic_insurance_plan do
    clinic_insurer
    sequence(:name) { |n| "Plano #{n}" }
  end
end
