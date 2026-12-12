# frozen_string_literal: true

FactoryBot.define do
  factory :tracked_link do
    inbox { create(:channel_whatsapp, sync_templates: false, validate_provider_config: false).inbox }
    account { inbox.account }
    sequence(:name) { |n| "Link #{n}" }
    origem { 'Google Meu Negócio' }
    campaign_name { 'Unidade Centro' }
    message_text { 'Olá! Quero agendar uma avaliação.' }
  end
end
