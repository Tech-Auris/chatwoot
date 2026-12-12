# == Schema Information
#
# Table name: loss_reasons
#
#  id          :bigint           not null, primary key
#  active      :boolean          default(TRUE), not null
#  ai_context  :text
#  ai_fallback :boolean          default(FALSE), not null
#  name        :string           not null
#  position    :integer          default(0), not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#
# Indexes
#
#  index_loss_reasons_on_ai_fallback  (ai_fallback) UNIQUE WHERE ai_fallback
#  index_loss_reasons_on_name         (name) UNIQUE
#  index_loss_reasons_on_position     (position)
#
# `ai_context` tells the FUP when the reason applies, so the AI can pick it
# for a lead it gives up on; the `ai_fallback` reason is used when none fits.
class LossReason < ApplicationRecord
  has_many :funnel_stage_changes, dependent: :nullify

  validates :name, presence: true, uniqueness: true
  validates :ai_fallback, uniqueness: true, if: :ai_fallback?
  validates :position, presence: true, numericality: { only_integer: true, greater_than_or_equal_to: 0 }

  scope :active, -> { where(active: true) }
  scope :ordered, -> { order(:position, :id) }
end
