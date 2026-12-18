class Api::V1::Accounts::BaseController < Api::BaseController
  include SwitchLocale
  include EnsureCurrentAccountHelper
  include MasksContactPii
  before_action :current_account
  include ProfessionalAccess
  around_action :switch_locale_using_account_locale
end
