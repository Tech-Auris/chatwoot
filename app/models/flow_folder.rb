# A folder on the Fluxos screen (like n8n's): folders nest, and deleting one
# hands its flows and subfolders to its parent.
# == Schema Information
#
# Table name: flow_folders
#
#  id         :bigint           not null, primary key
#  name       :string           not null
#  created_at :datetime         not null
#  updated_at :datetime         not null
#  account_id :bigint           not null
#  parent_id  :bigint
#
# Indexes
#
#  index_flow_folders_on_account_id  (account_id)
#  index_flow_folders_on_parent_id   (parent_id)
#
class FlowFolder < ApplicationRecord
  belongs_to :account
  belongs_to :parent, class_name: 'FlowFolder', optional: true
  has_many :children, class_name: 'FlowFolder', foreign_key: :parent_id, inverse_of: :parent, dependent: nil
  has_many :flows, foreign_key: :folder_id, inverse_of: :folder, dependent: nil

  validates :name, presence: true, length: { maximum: 255 }
  validate :parent_in_account

  # Flows (deleted ones too, so a restore finds a folder) and subfolders move up one level.
  def destroy_into_parent!
    transaction do
      account.flows.where(folder_id: id).update_all(folder_id: parent_id) # rubocop:disable Rails/SkipsModelValidations
      account.flow_folders.where(parent_id: id).update_all(parent_id: parent_id) # rubocop:disable Rails/SkipsModelValidations
      destroy!
    end
  end

  def as_json_payload
    { id: id, name: name, parent_id: parent_id, created_at: created_at.to_i, updated_at: updated_at.to_i }
  end

  private

  def parent_in_account
    errors.add(:parent, :invalid) if parent && parent.account_id != account_id
  end
end
