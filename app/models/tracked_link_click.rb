# One human opening a TrackedLink (preview bots are not recorded). Kept even
# when the lead deletes the code from the message, so the link's click count is
# right and a time-based match can be switched on later without a migration.
# `conversation_id` is set once a conversation is attributed through the code.
class TrackedLinkClick < ApplicationRecord
  PARAM_KEYS = %w[utm_source utm_medium utm_campaign utm_term utm_content gclid fbclid].freeze

  belongs_to :tracked_link
  belongs_to :account
  belongs_to :inbox
  belongs_to :conversation, optional: true

  scope :unmatched, -> { where(conversation_id: nil) }
end
