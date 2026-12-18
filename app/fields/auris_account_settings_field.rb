require 'administrate/field/base'

# Auris-flavor account toggles rendered as a single Administrate field
# in the Super Admin → Accounts edit page. The grid visual mirrors the
# Enterprise "All features" widget so operators get the same look-and-feel
# regardless of edition. They are boolean columns on `accounts`, except
# `allow_dynamic_special_scenario`, which lives in `accounts.settings`, and
# `delayed_automations`, an account feature flag (the Enterprise features
# grid, where flags normally live, is not shipped in our build).
class AurisAccountSettingsField < Administrate::Field::Base
  def to_s
    'Auris settings'
  end

  def options
    [
      { key: :funnel_enabled, label: 'Funnel', checked: resource.funnel_enabled },
      { key: :ai_status_uses_attribute, label: 'AI status from attribute', checked: resource.ai_status_uses_attribute },
      { key: :reopen_hands_to_ai, label: 'Reopen hands back to the AI', checked: resource.reopen_hands_to_ai },
      { key: :multi_language_ai, label: 'Multi-language AI', checked: resource.multi_language_ai },
      { key: :whatsapp_groups_enabled, label: 'WhatsApp groups (QR Code)', checked: resource.whatsapp_groups_enabled },
      { key: :allow_dynamic_special_scenario, label: 'Dynamic special scenarios', checked: resource.allow_dynamic_special_scenario },
      { key: :delayed_automations, label: 'Delayed automations', checked: resource.feature_delayed_automations? },
      { key: :flow_builder, label: 'Flow builder', checked: resource.feature_flow_builder? },
      { key: :internal_onboarding_migrated, label: 'Clinic data in Auris (Dashboard migrated)', checked: resource.internal_onboarding_migrated },
      { key: :erp_enabled, label: 'Prontuário Auris (Padrão plan)', checked: resource.erp_enabled }
    ]
  end

  # CPFs held by more than one patient of the account, with how many. Shown next to
  # the Prontuário Auris toggle as a warning: the operator decides, nothing blocks.
  def duplicate_cpfs
    resource.patients.where.not(cpf: [nil, '']).group(:cpf).having('COUNT(*) > 1').order(:cpf).count
  end
end
