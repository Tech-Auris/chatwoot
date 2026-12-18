FactoryBot.define do
  factory :clinical_form_template do
    account
    sequence(:name) { |n| "Anamnese #{n}" }
    kind { 'anamnesis' }
    fields { [{ 'key' => 'complaint', 'label' => 'Queixa principal', 'type' => 'text' }] }
  end

  factory :clinical_record do
    account
    patient { association :patient, account: account }
    professional { association :professional, account: account }
    kind { 'anamnesis' }
    title { 'Anamnese' }
    fields { [{ 'key' => 'complaint', 'label' => 'Queixa principal', 'type' => 'text' }] }
    content { { answers: { complaint: 'Dor de cabeça' } }.to_json }
  end
end
