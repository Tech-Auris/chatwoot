FactoryBot.define do
  factory :flow do
    account
    sequence(:name) { |n| "Fluxo #{n}" }
    draft_graph { Flow.empty_graph }
  end
end
