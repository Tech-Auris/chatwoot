# What happened to a clinic proposal (Quote) and who did it: a member (User), the patient through
# the link (Patient) or nobody (the daily expiration).
class QuoteEvent < ApplicationRecord
  EVENTS = %w[created sent link_copied viewed approved rejected awaiting_financing executed expired].freeze

  belongs_to :quote
  belongs_to :actor, polymorphic: true, optional: true

  validates :event, inclusion: { in: EVENTS }
end
