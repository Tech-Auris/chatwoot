json.settings resource.settings
json.created_at resource.created_at
if resource.custom_attributes.present?
  json.custom_attributes do
    json.plan_name resource.custom_attributes['plan_name']
    json.subscribed_quantity resource.custom_attributes['subscribed_quantity']
    json.subscription_status resource.custom_attributes['subscription_status']
    json.subscription_ends_on resource.custom_attributes['subscription_ends_on']
    json.website resource.custom_attributes['website'] if resource.custom_attributes['website'].present?
    json.industry resource.custom_attributes['industry'] if resource.custom_attributes['industry'].present?
    json.company_size resource.custom_attributes['company_size'] if resource.custom_attributes['company_size'].present?
    json.timezone resource.custom_attributes['timezone'] if resource.custom_attributes['timezone'].present?
    json.logo resource.custom_attributes['logo'] if resource.custom_attributes['logo'].present?
    json.referral_source resource.custom_attributes['referral_source'] if resource.custom_attributes['referral_source'].present?
    json.brand_info resource.custom_attributes['brand_info'] if resource.custom_attributes['brand_info'].present?
    json.onboarding_step resource.onboarding_step if resource.onboarding_step.present?
    json.marked_for_deletion_at resource.custom_attributes['marked_for_deletion_at'] if resource.custom_attributes['marked_for_deletion_at'].present?
    if resource.custom_attributes['marked_for_deletion_reason'].present?
      json.marked_for_deletion_reason resource.custom_attributes['marked_for_deletion_reason']
    end
  end
end
json.domain @account.domain
json.features @account.enabled_features
# With the flow builder, the Automations menu retires once every rule was brought into Fluxos.
json.automations_retired @account.feature_flow_builder? && !@account.automation_rules.standalone.exists?
json.flow_assistant_available @account.feature_flow_builder? && Flows::AssistantService.api_key(@account).present?
json.id @account.id
json.locale @account.locale
json.name @account.name
json.average_ticket @account.average_ticket
json.erp_source_id @account.erp_source_id
json.funnel_enabled @account.funnel_enabled
json.internal_onboarding_migrated @account.internal_onboarding_migrated
json.erp_enabled @account.erp_enabled
# The clinic's connected ERP (nil without one) and the categories it lists to link the clinic records.
erp_integration = ErpCatalog::Source.integration_for(@account)
json.erp_catalog_name erp_integration&.erp_source&.name
json.erp_catalog_categories ErpCatalog::Source.for(@account, erp_integration)&.categories || []
json.ai_status_uses_attribute @account.ai_status_uses_attribute
json.multi_language_ai @account.multi_language_ai
json.whatsapp_groups_enabled @account.whatsapp_groups_enabled
json.mcp_enabled @account.mcp_enabled
json.mcp_enabled_at @account.mcp_enabled_at&.to_i
json.mcp_enabled_by_name @account.mcp_enabled_by&.name
json.inbox_view_menu_enabled @account.inbox_view_menu_enabled
json.help_center_menu_enabled @account.help_center_menu_enabled
json.campaigns_live_chat_menu_enabled @account.campaigns_live_chat_menu_enabled
json.campaigns_sms_menu_enabled @account.campaigns_sms_menu_enabled
json.virtual_clinic_enabled @account.virtual_clinic_enabled
json.agenda_enabled Agenda::Source.available?(@account)
json.settings_macros_menu_enabled @account.settings_macros_menu_enabled
json.support_email @account.support_email
json.status @account.status
# The delinquency ladder, for the overdue warning on the platform.
json.billing_overdue_since @account.billing_overdue_since
json.suspension_on Billing::DelinquencyLadder.new(@account).suspension_on
# Older monthly customers: the day the AI is turned off (a warning until then).
json.billing_ai_off_on Billing::DelinquencyLadder.new(@account).ai_off_on
json.billing_invoice_url @account.billing_invoice_url
# The license renewal bar (LicenseRenewal#phase): from 15 days before the due
# date until it is paid.
license_renewal = LicenseRenewal.current_for(@account)
renewal_phase = license_renewal&.phase
json.license_renewal renewal_phase && { due_on: license_renewal.due_on, url: license_renewal.public_url, phase: renewal_phase }
# The postpaid tokens, for the platform bar: the oldest token invoice past its
# warning (Billing::TokenInvoiceLadder) and the deadline to register a payment
# method (Billing::TokenPaymentRequirement).
json.billing_ai_hold_reasons @account.billing_ai_hold_reasons
token_overdue = @account.token_invoices.status_open.where.not(overdue_notice_at: nil).order(:due_on).first
json.token_overdue token_overdue && {
  period: token_overdue.period, amount: token_overdue.amount, due_on: token_overdue.due_on, ai_off_on: token_overdue.ai_off_on,
  ai_off: token_overdue.ai_off_at.present?, url: token_overdue.hosted_invoice_url
}
payment_missing_ai_off_on = Billing::TokenNoticeMessageBuilder.payment_missing_ai_off_on(@account)
json.token_payment_missing_ai_off_on(@account.token_payment_method_none? ? payment_missing_ai_off_on : nil)
json.environment @account.environment
json.secretary_version_name @account.account_secretary&.secretary_version&.name
json.clickup_integration_enabled Integrations::Clickup::Setup.ready?
json.simulator_inbox_id @account.simulator_inbox_id
json.cache_keys @account.cache_keys
