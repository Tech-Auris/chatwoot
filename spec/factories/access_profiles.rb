FactoryBot.define do
  factory :access_profile do
    account
    sequence(:name) { |n| "Perfil #{n}" }
    base_role { :agent }
    permissions { {} }
  end
end
