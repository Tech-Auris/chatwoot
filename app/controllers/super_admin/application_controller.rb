# All Administrate controllers inherit from this
# `Administrate::ApplicationController`, making it the ideal place to put
# authentication logic or other before_actions.
#
# If you want to add pagination or other controller-level concerns,
# you're free to overwrite the RESTful controller actions.
class SuperAdmin::ApplicationController < Administrate::ApplicationController
  include ActionView::Helpers::TagHelper
  include ActionView::Context
  include SuperAdmin::NavigationHelper
  include SuperAdminHomeRedirect

  helper_method :render_vue_component, :settings_open?, :settings_pages, :reports_open?, :reports_pages,
                :financial_open?, :financial_pages,
                :commercial_open?, :commercial_pages,
                :operations_open?, :operations_pages,
                :ai_open?, :ai_pages
  # authenticiation done via devise : SuperAdmin Model
  before_action :authenticate_super_admin!
  before_action :enforce_mfa_setup!
  before_action :authorize_console_section!
  around_action :with_audit_context

  # Controllers a finance-only super admin may reach. Everything under
  # Financeiro, plus what any signed-in admin needs to manage their own session:
  # profile, MFA and logout. Anything not listed is refused — a new console
  # section is out of reach until somebody decides otherwise, which is the safe
  # direction for a permission list to fail in.
  # Controllers a sales-only super admin may reach. Same allowlist shape as the
  # finance role: a console section added later is out of reach until somebody
  # decides otherwise.
  COMMERCIAL_ALLOWED_CONTROLLERS = %w[
    super_admin/commercial/quotes
    super_admin/commercial/reservations
    super_admin/commercial/contracts
    super_admin/commercial/discounts
    super_admin/commercial/offers
    super_admin/terms_acceptances
    super_admin/profile/mfa
    super_admin/sessions/mfa_challenge
    super_admin/devise/sessions
  ].freeze

  FINANCIAL_ALLOWED_CONTROLLERS = %w[
    super_admin/financial/products
    super_admin/financial/customer_links
    super_admin/financial/subscriptions
    super_admin/financial/invoices
    super_admin/financial/token_billings
    super_admin/financial/coupons
    super_admin/financial/pix_renewals
    super_admin/financial/renewal_registrations
    super_admin/terms_acceptances
    super_admin/profile/mfa
    super_admin/sessions/mfa_challenge
    super_admin/devise/sessions
  ].freeze

  # The legal team reaches the terms audit only.
  LEGAL_ALLOWED_CONTROLLERS = %w[
    super_admin/terms_acceptances
    super_admin/profile/mfa
    super_admin/sessions/mfa_challenge
    super_admin/devise/sessions
  ].freeze

  # Override this value to specify the number of elements to display at a time
  # on index pages. Defaults to 20.
  # def records_per_page
  #   params[:per_page] || 20
  # end

  def order
    @order ||= Administrate::Order.new(
      params.fetch(resource_name, {}).fetch(:order, 'id'),
      params.fetch(resource_name, {}).fetch(:direction, 'desc')
    )
  end

  private

  def enforce_mfa_setup!
    deadline = Mfa::EnforcementService.new(user: current_super_admin).setup_deadline
    return unless deadline

    if deadline.past?
      sign_out(:super_admin)
      redirect_to super_admin_session_path, flash: { error: I18n.t('errors.mfa.setup_overdue') }
    else
      flash.now[:mfa_setup] = I18n.t('errors.mfa.setup_pending', date: deadline.in_time_zone('America/Sao_Paulo').strftime('%d/%m/%Y %H:%M'))
    end
  end

  def authorize_console_section!
    return unless current_super_admin&.restricted?
    return if allowed_controllers.include?(params[:controller])

    # The dashboard itself is not on any restricted allowlist, so it can never
    # be the destination — sending them there just re-triggers this filter and
    # loops. Land them on the section's home instead.
    redirect_to super_admin_home_path_for(current_super_admin), alert: restricted_section_alert
  end

  # Changes made here show up in the account's activity log as this super admin.
  def with_audit_context
    Current.audit_actor = current_super_admin
    Current.audit_source = 'super_admin'
    Current.audit_ip = request.remote_ip
    Current.audit_request_id = request.request_id
    yield
  ensure
    Current.reset
  end

  def allowed_controllers
    return COMMERCIAL_ALLOWED_CONTROLLERS if current_super_admin.commercial_only?
    return LEGAL_ALLOWED_CONTROLLERS if current_super_admin.legal_only?

    FINANCIAL_ALLOWED_CONTROLLERS
  end

  def restricted_section_alert
    return 'Seu acesso é restrito à seção Comercial.' if current_super_admin.commercial_only?
    return 'Seu acesso é restrito aos aceites dos Termos.' if current_super_admin.legal_only?

    'Seu acesso é restrito à seção Financeiro.'
  end

  def render_vue_component(component_name, props = {})
    html_options = {
      id: 'app',
      data: {
        component_name: component_name,
        props: props.to_json
      }
    }
    content_tag(:div, '', html_options)
  end

  def invalid_action_perfomed
    # rubocop:disable Rails/I18nLocaleTexts
    flash[:error] = 'Invalid action performed'
    # rubocop:enable Rails/I18nLocaleTexts
    redirect_back(fallback_location: root_path)
  end
end
