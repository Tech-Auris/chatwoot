# A write an AI teammate asked for (T10). The model never writes: it only
# creates one of these, and the action runs once, on the server, with the
# saved (or edited) parameters, when the person it works for approves it in
# the card. The one-use token and the pending → executing switch make sure it
# never runs twice. Stopping the answer or the run discards it.
class VirtualClinicPendingAction < ApplicationRecord
  belongs_to :account
  belongs_to :user
  belongs_to :message, class_name: 'VirtualClinicMessage', optional: true
  belongs_to :run, class_name: 'VirtualClinicRoutineRun', optional: true
  belongs_to :decided_by, class_name: 'User', optional: true

  enum :status, { pending: 0, executing: 1, executed: 2, refused: 3, failed: 4, discarded: 5 }

  validates :agent_key, :action_key, :token_digest, presence: true
  validates :action_key, inclusion: { in: ->(_) { VirtualClinic::WriteActions.keys } }

  attr_reader :token

  before_validation :issue_token, on: :create

  def self.discard_for(message_id: nil, run_id: nil)
    scope = pending.where(message_id: message_id).or(pending.where(run_id: run_id).where.not(run_id: nil))
    scope.update_all(status: statuses[:discarded], updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
  end

  def token_matches?(candidate)
    candidate.present? && ActiveSupport::SecurityUtils.secure_compare(self.class.digest(candidate), token_digest)
  end

  # The token goes only to the person who decides; a new one each time it is read.
  def reissue_token!
    issue_token
    save!
    token
  end

  def edited?
    params != original_params
  end

  def action
    VirtualClinic::WriteActions.build(action_key, account, params)
  end

  def as_json(*)
    current = action
    { id: id, agent_key: agent_key, action_key: action_key, status: status, params: params, original_params: original_params,
      reason: reason, summary: current.summary, target: current.target, fields: current.class.editable_fields,
      edited: edited?, error: error, run_id: run_id, message_id: message_id, decided_at: decided_at&.to_i,
      created_at: created_at.to_i }
  end

  def self.digest(token)
    Digest::SHA256.hexdigest(token.to_s)
  end

  private

  def issue_token
    @token = SecureRandom.urlsafe_base64(24)
    self.token_digest = self.class.digest(@token)
  end
end
