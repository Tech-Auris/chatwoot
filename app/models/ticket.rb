# == Schema Information
#
# Table name: tickets
#
#  id                     :bigint           not null, primary key
#  approval_decided_at    :datetime
#  approval_status        :integer          default("not_required"), not null
#  clickup_status_name    :string
#  clickup_task_url       :string
#  comportamento_esperado :text
#  context_type           :string           not null
#  original_expected      :text
#  original_problem       :text
#  rejection_reason       :text
#  relatar_problema       :text             not null
#  resposta_notified_at   :datetime
#  resposta_para_cliente  :text
#  sync_attempts          :integer          default(0), not null
#  sync_error             :text
#  sync_status            :integer          default("pending_sync"), not null
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#  account_id             :bigint           not null
#  approved_by_id         :bigint
#  clickup_status_id      :string
#  clickup_task_id        :string
#  context_id             :bigint           not null
#  conversation_id        :bigint
#  user_id                :bigint
#
# Indexes
#
#  index_tickets_on_account_id                             (account_id)
#  index_tickets_on_account_id_and_approval_status         (account_id,approval_status)
#  index_tickets_on_account_id_and_created_at              (account_id,created_at)
#  index_tickets_on_account_id_and_user_id_and_created_at  (account_id,user_id,created_at)
#  index_tickets_on_approved_by_id                         (approved_by_id)
#  index_tickets_on_clickup_task_id                        (clickup_task_id) UNIQUE WHERE (clickup_task_id IS NOT NULL)
#  index_tickets_on_context_type_and_context_id            (context_type,context_id)
#  index_tickets_on_conversation_id                        (conversation_id)
#  index_tickets_on_user_id                                (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id) ON DELETE => cascade
#  fk_rails_...  (approved_by_id => users.id) ON DELETE => nullify
#  fk_rails_...  (conversation_id => conversations.id) ON DELETE => cascade
#  fk_rails_...  (user_id => users.id) ON DELETE => nullify
#
class Ticket < ApplicationRecord
  belongs_to :account
  # user (agent who opened the ticket) is nullable so a removed agent doesn't
  # take historic tickets down with them — manager view + audit still work.
  belongs_to :user, optional: true
  belongs_to :conversation, optional: true
  belongs_to :context, polymorphic: true
  # Who approved or rejected the ticket (see `approval_status`).
  belongs_to :approved_by, class_name: 'User', optional: true
  has_many :ticket_updates, dependent: :destroy
  # Files the operator attached when opening the ticket. They are uploaded to ClickUp once the task
  # exists (CreateTaskJob), then purged here.
  has_many_attached :attachments

  # 3-state machine that tracks the ClickUp create-task job.
  # - `pending_sync`: local ticket exists, CreateTaskJob has not (yet) landed
  #   a ClickUp task id on it. Blocks comment/attachment jobs.
  # - `synced`: happy path. clickup_task_id, url, and status are populated.
  # - `sync_failed`: the CreateTaskJob exhausted its retries. Ticket stays
  #   readable in Meus Tickets so the agent knows something went wrong; the
  #   ops team can retry from Super Admin (PR3).
  enum :sync_status, {
    pending_sync: 0,
    synced: 1,
    sync_failed: 2
  }, prefix: :sync

  # Manager approval before the ticket goes to Auris (account setting `ticket_approval_required`).
  # Kept apart from `sync_status`: only `not_required` and `approved` tickets are sent to ClickUp.
  enum :approval_status, {
    not_required: 0,
    pending: 1,
    approved: 2,
    rejected: 3
  }, prefix: :approval

  validates :context_type, presence: true, inclusion: { in: %w[Message] }
  validates :context_id, presence: true
  validates :relatar_problema, presence: true, length: { maximum: 5000 }
  validates :comportamento_esperado, presence: true, length: { maximum: 5000 }
  validates :rejection_reason, presence: true, length: { maximum: 5000 }, if: :approval_rejected?

  scope :for_user, ->(u) { where(user_id: u.id) }
  scope :for_account, ->(a) { where(account_id: a.id) }
  # Newest-first by id — since ids are monotonic per pk this matches
  # created_at desc, but sorting on the pk lets the query hit the primary
  # key index directly without a secondary sort on created_at.
  scope :recent_first, -> { order(id: :desc) }

  # Human-facing ticket reference — same value as the primary key, wrapped
  # in a dedicated method so we can promote it to a distinct sequence or
  # prefix format later without touching every serializer/UI. Used in Meus
  # Tickets, on the ClickUp task description ("TicketId = <n>" until product
  # picks a custom field), and by operators cross-referencing a ticket over
  # chat / phone.
  def display_id
    id
  end

  # Who may approve the account's tickets: holders of `tickets.approve` (administrators included),
  # never the AI user.
  def self.approvers_for(account)
    FeatureAccess.new(account).users_with('tickets.approve').where.not(id: Conversation.ai_user_id)
  end

  def sendable?
    approval_not_required? || approval_approved?
  end

  # Replaces the texts with the approver's version, keeping what the author wrote the first time.
  def edit_texts(attributes)
    texts = attributes.to_h.stringify_keys.slice('relatar_problema', 'comportamento_esperado')
    assign_attributes(texts.transform_values { |value| value.to_s.strip })
    self.original_problem ||= relatar_problema_was if relatar_problema_changed?
    self.original_expected ||= comportamento_esperado_was if comportamento_esperado_changed?
  end

  # Both return false when another approver decided first; the lock keeps a double click (or two
  # approvers) from sending the ticket twice.
  def approve!(user, attributes = {})
    decided = with_lock do
      next false unless approval_pending?

      edit_texts(attributes)
      update!(approval_status: :approved, approved_by: user, approval_decided_at: Time.current)
    end
    Integrations::Clickup::CreateTaskJob.perform_later(id) if decided
    decided
  end

  def reject!(user, reason)
    with_lock do
      next false unless approval_pending?

      update!(approval_status: :rejected, approved_by: user, approval_decided_at: Time.current, rejection_reason: reason.to_s.strip)
    end
  end

  # Pushes the fresh ticket to every open Meus Tickets tab that lists it: the author, managers and
  # approvers (administrators are approvers).
  def broadcast_update(notify:)
    tokens = [user&.pubsub_token]
    tokens.concat(account.managers.pluck(:pubsub_token))
    tokens.concat(self.class.approvers_for(account).pluck(:pubsub_token))
    tokens = tokens.compact_blank.uniq
    return if tokens.blank?

    ::ActionCableBroadcastJob.perform_later(tokens, 'ticket.updated', { account_id: account_id, ticket: push_event_data, notify: notify })
  end

  # Serialization used by the ActionCable broadcast when the webhook applies
  # a status/response change. The frontend Vuex store consumes the same
  # shape as the JBuilder index/show responses so the record swaps in place.
  def push_event_data
    core_fields.merge(clickup_fields).merge(approval_fields).merge(
      resposta_para_cliente: resposta_para_cliente,
      resposta_notified_at: resposta_notified_at,
      updates: ticket_updates_payload,
      user: user_push_event_data,
      created_at: created_at,
      updated_at: updated_at
    )
  end

  # Chronological Atualização timeline (oldest → newest) rendered as a
  # data | quem | texto grid on the detail modal. Auris entries come from
  # ClickUp's "Resposta para o Cliente"; user entries come from
  # "Adicionar mais informação" comments.
  def ticket_updates_payload
    ticket_updates.chronological.map do |update|
      {
        id: update.id,
        actor_name: update.actor_name,
        user_id: update.user_id,
        body: update.body,
        created_at: update.created_at
      }
    end
  end

  private

  def core_fields
    {
      id: id,
      display_id: display_id,
      account_id: account_id,
      conversation_id: conversation_id,
      conversation_display_id: conversation&.display_id,
      message_id: context_type == 'Message' ? context_id : nil,
      relatar_problema: relatar_problema,
      comportamento_esperado: comportamento_esperado,
      sync_status: sync_status,
      sync_error: sync_error
    }
  end

  def approval_fields
    {
      approval_status: approval_status,
      approved_by: approved_by && { id: approved_by.id, name: approved_by.name },
      approval_decided_at: approval_decided_at,
      rejection_reason: rejection_reason,
      original_problem: original_problem,
      original_expected: original_expected
    }
  end

  def clickup_fields
    {
      clickup_task_id: clickup_task_id,
      clickup_task_url: clickup_task_url,
      clickup_status_id: clickup_status_id,
      clickup_status_name: clickup_status_name
    }
  end

  def user_push_event_data
    return nil if user.blank?

    { id: user.id, name: user.name, email: user.email }
  end
end
