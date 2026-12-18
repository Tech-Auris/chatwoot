FactoryBot.define do
  factory :virtual_clinic_agent do
    account
    sequence(:key) { |n| "agente_#{n}" }
    name { 'Financeiro' }
    title { 'Financeiro' }
    role { 'financeiro' }
    scope { 'contas da clínica' }
    origin { :clinic }
    who_can_talk { %w[manager] }
  end
end
