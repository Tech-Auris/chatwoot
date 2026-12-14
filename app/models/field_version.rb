# A previous value of a field that changes how the secretary behaves (account
# prompts, special scenarios, reminder templates, follow-up and AI setup), kept
# so a super admin can see who changed it and go back to it. Only the last
# MAX_PER_FIELD of each record and field are kept (see FieldVersionable).
#
# Super Admin only: the clinic's change history (ActivityLog) keeps hiding
# these texts, and no account API reads this table.
# == Schema Information
#
# Table name: field_versions
#
#  id               :bigint           not null, primary key
#  actor_label      :string
#  actor_type       :string           not null
#  field            :string           not null
#  source           :string           not null
#  value            :jsonb            not null
#  versionable_type :string           not null
#  created_at       :datetime         not null
#  account_id       :bigint           not null
#  actor_id         :bigint
#  versionable_id   :bigint           not null
#
# Indexes
#
#  index_field_versions_on_account_id              (account_id)
#  index_field_versions_on_versionable_and_field  (versionable_type,versionable_id,field,created_at)
#
# Foreign Keys
#
#  fk_rails_...  (account_id => accounts.id) ON DELETE => cascade
#
class FieldVersion < ApplicationRecord
  MAX_PER_FIELD = 3
  SOURCE_LABELS = { 'super_admin' => 'tela', 'api' => 'MCP' }.freeze

  belongs_to :account
  belongs_to :versionable, polymorphic: true

  scope :recent_first, -> { order(created_at: :desc, id: :desc) }

  # Keeps `value` as the previous value of `field`, with the same actor and
  # source as the ActivityLog row of the same save, and drops the older ones.
  def self.record!(versionable, field, value)
    actor = Current.audit_actor || Current.user
    create!(
      account_id: versionable.field_versions_account_id, versionable: versionable, field: field,
      value: ActivityLog.scrub(value),
      actor_type: actor ? actor.class.name : 'System', actor_id: actor&.id, actor_label: actor&.name,
      source: Current.audit_source || 'job'
    )
    stale = where(versionable: versionable, field: field).recent_first.offset(MAX_PER_FIELD).pluck(:id)
    where(id: stale).delete_all if stale.any?
  end

  # The MCP is used by the AI agents, each with its own super admin user.
  def actor_kind
    case source
    when 'api' then 'agente de IA'
    when 'job' then 'sistema'
    else 'pessoa'
    end
  end

  def source_label
    SOURCE_LABELS.fetch(source, source)
  end
end
