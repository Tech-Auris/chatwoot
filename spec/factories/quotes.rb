FactoryBot.define do
  factory :quote do
    account
    clinic_unit { association :clinic_unit, account: account }
    patient { association :patient, account: account, phone_number: '+5511987654321' }

    after(:build) do |quote|
      quote.items.build(name: 'Consulta', quantity: 1, unit_amount_cents: 30_000) if quote.items.empty?
    end
  end
end
