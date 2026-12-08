# frozen_string_literal: true

FactoryBot.define do
  factory :tracked_link_click do
    tracked_link
    account { tracked_link.account }
    inbox { tracked_link.inbox }
    params { {} }
    user_agent { 'Mozilla/5.0 (iPhone)' }
  end
end
