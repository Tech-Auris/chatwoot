# A click of a Free account (no `erp_enabled`) on something of the Prontuário Auris
# (Padrão plan): a padlock (`lock_click`) or "Contratar o Prontuário Auris" in the
# upgrade invite (`contract_click`). Feeds the interest and friction metrics, listed
# on the account in Super Admin; a `contract_click` also tells the sales team on WhatsApp.
class PlanUpgradeEvent < ApplicationRecord
  SCREENS = %w[agenda_new agenda_edit agenda_block medical_record proposals financial patient_record patient_insurance
               professional_login].freeze

  belongs_to :account
  belongs_to :user

  enum :kind, { lock_click: 0, contract_click: 1 }

  validates :kind, presence: true
  validates :screen, inclusion: { in: SCREENS }

  after_create_commit -> { PlanUpgrade::NotifyJob.perform_later(id) }, if: :contract_click?
end
