json.access_token resource.access_token.token
json.account_id resource.active_account_user&.account_id
json.available_name resource.available_name
json.avatar_url resource.avatar_url
json.confirmed resource.confirmed?
json.display_name resource.display_name
json.message_signature resource.message_signature
json.email resource.email
json.hmac_identifier resource.hmac_identifier if GlobalConfig.get('CHATWOOT_INBOX_HMAC_KEY')['CHATWOOT_INBOX_HMAC_KEY'].present?
json.id resource.id
json.inviter_id resource.active_account_user&.inviter_id
json.name resource.name
json.provider resource.provider
json.pubsub_token resource.pubsub_token
json.custom_attributes resource.custom_attributes if resource.custom_attributes.present?
json.role resource.active_account_user&.role
json.ui_settings resource.ui_settings
json.last_seen_release_tag resource.last_seen_release_tag
json.unseen_release_tag(
  begin
    latest_tag = Release::CatalogService.latest&.dig('tag')
    latest_tag if latest_tag.present? && latest_tag != resource.last_seen_release_tag
  end
)
json.uid resource.uid
json.type resource.type
# For the MCP to pick the tools of a restricted super admin; the API is what enforces it.
json.super_admin_role resource.super_admin_role if resource.is_a?(SuperAdmin)
mfa_enforcement = Mfa::EnforcementService.new(user: resource)
json.mfa_required mfa_enforcement.required?
json.mfa_setup_deadline mfa_enforcement.setup_deadline
json.accounts do
  json.array! resource.account_users do |account_user|
    json.id account_user.account_id
    json.name account_user.account.name
    json.status account_user.account.status
    # The delinquency ladder, for the suspended screen (the account API answers
    # 401 once the account is suspended).
    json.billing_overdue_since account_user.account.billing_overdue_since
    json.suspension_on Billing::DelinquencyLadder.new(account_user.account).suspension_on
    json.billing_invoice_url account_user.account.billing_invoice_url
    # The renewal page, for "Renovar agora" on the suspended screen.
    json.renewal_url LicenseRenewal.current_for(account_user.account)&.public_url
    json.onboarding_step account_user.account.onboarding_step
    json.active_at account_user.active_at
    json.role account_user.role
    json.mcp_enabled account_user.account.mcp_enabled
    json.permissions account_user.permissions
    json.feature_access FeatureAccess.new(account_user.account).granted(account_user)
    json.access_profile_id account_user.access_profile_id
    # the actual availability user has configured
    json.availability account_user.availability
    # availability derived from presence
    json.availability_status account_user.availability_status
    json.auto_offline account_user.auto_offline
    json.partial! 'api/v1/models/account_user', account_user: account_user if ChatwootApp.enterprise?
  end
end
