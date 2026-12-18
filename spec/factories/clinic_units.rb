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

FactoryBot.define do
  factory :procedure_category_kind do
    sequence(:key) { |n| "kind_#{n}" }
    sequence(:name) { |n| "Tipo #{n}" }
  end

  factory :clinic_procedure_category do
    clinic_unit
    association :kind, factory: :procedure_category_kind
  end

  factory :clinic_procedure do
    clinic_unit
    sequence(:name) { |n| "Procedimento #{n}" }
  end
end

FactoryBot.define do
  factory :professional do
    account
    sequence(:name) { |n| "Profissional #{n}" }
  end

  factory :professional_unit do
    professional
    clinic_unit { association :clinic_unit, account: professional.account }
  end
end
