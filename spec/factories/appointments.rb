FactoryBot.define do
  factory :appointment do
    account
    conversation { association :conversation, account: account }
    contact { conversation.contact }
    status { :scheduled }

    # Booked in the native Agenda (Appointment.native); without it, one reported by the n8n funnel sync.
    trait :native do
      created_via { :reception }
    end
  end
end
