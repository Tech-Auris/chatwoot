# One run of the Dashboard import for an account, started in Super Admin: a dry-run ("Simular /
# comparar") or an apply. Keeps the report so the team can check it before switching the account to
# Rails (`internal_onboarding_migrated`). A dry-run on an account already imported is the
# "Comparar com o Dashboard": nothing to create or update means the two sides match.
class DashboardMigrationRun < ApplicationRecord
  STATUSES = %w[running done failed].freeze

  belongs_to :account
  belongs_to :super_admin, class_name: 'User', optional: true

  validates :status, inclusion: { in: STATUSES }

  scope :recent, -> { order(created_at: :desc) }

  # Records the import would create or change (a dry-run with none = Rails matches the Dashboard).
  def pending_changes
    report.fetch('counts', {}).values.sum { |result| result.fetch('criados', 0) + result.fetch('atualizados', 0) }
  end
end
