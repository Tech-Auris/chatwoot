# What counts as an answer to the patient, and who gave it, in SQL: shared by
# the IA → Humano report and the Início page so both split the AI from the
# team the same way. Every fragment expects `messages` joined to `users` with
# `LEFT JOIN users ON messages.sender_type = 'User' AND users.id = messages.sender_id`.
module V2::Reports::ReplySql
  # `content_attributes` is a `json` column holding a double-encoded string,
  # so it is unwrapped to jsonb before reading any key.
  MESSAGE_ATTRS = "(messages.content_attributes#>>'{}')::jsonb".freeze

  # A public outgoing message that is not an automation, a campaign or a reaction.
  REPLY = <<~SQL.squish.freeze
    messages.message_type = 1 AND messages.private = false
    AND #{MESSAGE_ATTRS} ->> 'automation_rule_id' IS NULL
    AND messages.additional_attributes ->> 'campaign_id' IS NULL
    AND COALESCE(#{MESSAGE_ATTRS} ->> 'is_reaction', 'false') <> 'true'
  SQL

  # The AI writes as a regular user: the configured AI user, or any user named
  # after Auris (the n8n flows).
  AI_SENDER = "(users.id = :ai_user_id OR users.name ~* 'auris')".freeze

  # Sent from the WhatsApp app itself: an echo on Cloud, a sender-less
  # 'WhatsApp' message on Baileys/Z-API (Message#sent_from_whatsapp_phone?).
  PHONE_SENDER = <<~SQL.squish.freeze
    (#{MESSAGE_ATTRS} ->> 'external_echo' IS NOT NULL
     OR (messages.sender_id IS NULL AND #{MESSAGE_ATTRS} ->> 'external_sender_name' = 'WhatsApp'))
  SQL

  HUMAN_SENDER = "((users.id IS NOT NULL AND NOT #{AI_SENDER}) OR #{PHONE_SENDER})".freeze
end
