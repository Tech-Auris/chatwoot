# Approving or refusing a write an AI teammate asked for (T10). Only the
# person it was asked for decides, with the one-use token of the card, and
# only when their access profile lets them do the same thing by hand. An
# edit is checked again and the approval holds for the edited version. The
# action runs once (pending → executing in one UPDATE) with the saved values.
class VirtualClinic::PendingActionApproval
  class Error < StandardError; end

  def initialize(pending, account_user:, token:)
    @pending = pending
    @account_user = account_user
    @token = token
  end

  def approve!(edits = {})
    check!
    apply_edits!(edits)
    raise Error, I18n.t('virtual_clinic.write_actions.errors.not_allowed') unless @pending.action.allowed?(@account_user)
    raise Error, I18n.t('virtual_clinic.write_actions.errors.already_decided') unless claim!

    execute!
  end

  def refuse!
    check!
    raise Error, I18n.t('virtual_clinic.write_actions.errors.already_decided') unless claim!(:refused)

    audit('action_refused')
    @pending
  end

  private

  def check!
    raise Error, I18n.t('virtual_clinic.write_actions.errors.already_decided') unless @pending.pending?
    raise Error, I18n.t('virtual_clinic.write_actions.errors.token') unless @pending.token_matches?(@token)
  end

  def apply_edits!(edits)
    edits = edits.to_h.stringify_keys.slice(*@pending.action.class.editable_fields)
    return if edits.empty?

    edited = @pending.params.merge(edits)
    problem = VirtualClinic::WriteActions.build(@pending.action_key, @pending.account, edited).problem
    raise Error, problem if problem

    @pending.update!(params: edited)
  end

  def claim!(status = :executing)
    changes = { status: VirtualClinicPendingAction.statuses[status], decided_by_id: @account_user.user_id, decided_at: Time.current,
                updated_at: Time.current }
    claimed = VirtualClinicPendingAction.where(id: @pending.id, status: :pending).update_all(changes) == 1 # rubocop:disable Rails/SkipsModelValidations
    @pending.reload
    claimed
  end

  def execute!
    @pending.action.execute!(@account_user.user)
    @pending.update!(status: :executed)
    audit('action_executed')
    @pending
  rescue StandardError => e
    raise if e.is_a?(Error)

    @pending.update!(status: :failed, error: e.message.truncate(500))
    audit('action_failed')
    @pending
  end

  def audit(action)
    VirtualClinic::Audit.log(account: @pending.account, action: action, subject: @pending, user: @account_user.user,
                             agent_key: @pending.agent_key,
                             details: { action: @pending.action_key, params: @pending.params, edited: @pending.edited?,
                                        original_params: @pending.original_params, requested_for: @pending.user_id,
                                        error: @pending.error }.compact)
  end
end
