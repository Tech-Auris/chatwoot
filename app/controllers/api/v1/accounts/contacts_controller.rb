class Api::V1::Accounts::ContactsController < Api::V1::Accounts::BaseController # rubocop:disable Metrics/ClassLength
  # Only `sync_group` acts on a group's inbox; it checks access itself, after
  # making sure the contact is a group.
  include GroupInboxAccess
  skip_before_action :ensure_group_inbox_access
  include Sift
  include RequiresCapability
  sort_on :email, type: :string
  sort_on :name, internal_name: :order_on_name, type: :scope, scope_params: [:direction]
  sort_on :phone_number, type: :string
  sort_on :last_activity_at, internal_name: :order_on_last_activity_at, type: :scope, scope_params: [:direction]
  sort_on :created_at, internal_name: :order_on_created_at, type: :scope, scope_params: [:direction]
  sort_on :company_name, internal_name: :order_on_company_name, type: :scope, scope_params: [:direction]
  sort_on :city, internal_name: :order_on_city, type: :scope, scope_params: [:direction]
  sort_on :country, internal_name: :order_on_country_name, type: :scope, scope_params: [:direction]

  DEFAULT_PER_PAGE = 15
  ALLOWED_PER_PAGE = [15, 50, 100].freeze

  before_action :check_authorization
  before_action :set_pagination_params, only: [:index, :active, :search, :filter]
  before_action :fetch_contact, only: [:show, :update, :destroy, :avatar, :contactable_inboxes, :destroy_custom_attributes, :sync_group,
                                       :marketing_opt_out, :ai_status]
  before_action :set_include_contact_inboxes, only: [:index, :active, :search, :filter, :show, :update]
  # With the Contatos menu off the member keeps the contact panel of the conversations they see,
  # but not the contact list, its search and filters, nor any other contact.
  requires_capability 'module.contacts', only: [:index, :active, :search, :filter]
  before_action :ensure_contact_reachable, only: [:show, :update]
  before_action :ensure_pii_untouched, only: [:create, :update, :avatar, :destroy_custom_attributes]

  PII_FIELDS = %w[name avatar avatar_url phone_number email identifier].freeze

  def index
    @contacts = fetch_contacts(resolved_contacts)
    @contacts_count = @contacts.total_count
  end

  def search
    render json: { error: 'Specify search string with parameter q' }, status: :unprocessable_entity if params[:q].blank? && return

    contacts = if contact_pii_restricted?
                 Current.account.contacts.where(*Contacts::PiiSearch.condition(params[:q]))
               else
                 Current.account.contacts.where(
                   'name ILIKE :search OR email ILIKE :search OR phone_number ILIKE :search OR contacts.identifier LIKE :search',
                   search: "%#{params[:q].strip}%"
                 )
               end
    @contacts = fetch_contacts_with_has_more(with_patient_cpf(contacts))
  end

  def import
    render json: { error: I18n.t('errors.contacts.import.failed') }, status: :unprocessable_entity and return if params[:import_file].blank?

    ActiveRecord::Base.transaction do
      import = Current.account.data_imports.create!(data_type: 'contacts')
      import.import_file.attach(params[:import_file])
    end

    head :ok
  end

  def export
    column_names = params['column_names']
    filter_params = { :payload => params.permit!['payload'], :label => params.permit!['label'] }
    Account::ContactsExportJob.perform_later(Current.account.id, Current.user.id, column_names, filter_params)
    head :ok, message: I18n.t('errors.contacts.export.success')
  end

  # Auris: hands the CSV straight back to the browser. The upstream export
  # mails a link, which is useless on an instance with no outbound e-mail —
  # the operator would just wait for a file that never arrives.
  def export_download
    service = Contacts::ExportService.new(
      account: Current.account,
      user: Current.user,
      column_names: params['column_names'],
      params: { payload: params.permit!['payload'], label: params.permit!['label'] }
    )

    send_data service.perform, filename: service.filename, type: 'text/csv', disposition: 'attachment'
  end

  # returns online contacts
  def active
    contacts = Current.account.contacts.where(id: ::OnlineStatusTracker
                  .get_available_contact_ids(Current.account.id))
    @contacts = fetch_contacts(contacts)
    @contacts_count = @contacts.total_count
  end

  def show; end

  def filter
    result = ::Contacts::FilterService.new(Current.account, Current.user, params.permit!).perform
    contacts = result[:contacts]
    @contacts_count = result[:count]
    @contacts = fetch_contacts(contacts)
  rescue CustomExceptions::CustomFilter::InvalidAttribute,
         CustomExceptions::CustomFilter::InvalidOperator,
         CustomExceptions::CustomFilter::InvalidQueryOperator,
         CustomExceptions::CustomFilter::InvalidValue => e
    render_could_not_create_error(e.message)
  end

  def contactable_inboxes
    @all_contactable_inboxes = Contacts::ContactableInboxesService.new(contact: @contact).get
    @contactable_inboxes = @all_contactable_inboxes.select { |contactable_inbox| policy(contactable_inbox[:inbox]).show? }
  end

  # Turns the marketing opt-out on, from any caller, or off, only by a human:
  # the AI user and bots get 403 when they try to turn it off.
  def marketing_opt_out
    if ActiveModel::Type::Boolean.new.cast(params[:enabled])
      @contact.opt_out!(source: opt_out_source, user: human_user)
    else
      return head :forbidden unless human_user

      @contact.clear_opt_out!(user: human_user)
    end
    render :show
  end

  # "IA responde este contato": `enabled: false` makes the AI skip the contact
  # in every inbox and conversation; `true` lets it answer the next messages.
  def ai_status
    if ActiveModel::Type::Boolean.new.cast(params[:enabled])
      @contact.enable_ai!(Current.user)
    else
      @contact.disable_ai!(Current.user)
    end
    render :show
  end

  # TODO : refactor this method into dedicated contacts/custom_attributes controller class and routes
  def destroy_custom_attributes
    @contact.custom_attributes = @contact.custom_attributes.excluding(params[:custom_attributes])
    @contact.save!
  end

  def sync_group
    authorize @contact, :sync_group?
    raise ActionController::BadRequest, I18n.t('contacts.sync_group.not_a_group') if @contact.group_type_individual?
    raise ActionController::BadRequest, I18n.t('contacts.sync_group.no_identifier') if @contact.identifier.blank?
    return render json: { error: 'You do not have access to the inbox of this group' }, status: :unauthorized unless group_inbox_accessible?

    Contacts::SyncGroupJob.perform_later(@contact)
    head :accepted
  end

  def create
    ActiveRecord::Base.transaction do
      @contact = Current.account.contacts.new(permitted_params.except(:avatar_url))
      @contact.save!
      @contact_inbox = build_contact_inbox
      process_avatar_from_url
    end
  end

  def update
    @contact.assign_attributes(contact_update_params)
    @contact.save!
    process_avatar_from_url
  end

  def destroy
    if ::OnlineStatusTracker.get_presence(
      @contact.account.id, 'Contact', @contact.id
    )
      return render_error({ message: I18n.t('contacts.online.delete', contact_name: @contact.name.capitalize) },
                          :unprocessable_entity)
    end

    @contact.destroy!
    head :ok
  end

  def avatar
    @contact.avatar.purge if @contact.avatar.attached?
    @contact
  end

  private

  # TODO: Move this to a finder class
  def resolved_contacts
    return @resolved_contacts if @resolved_contacts

    @resolved_contacts = Current.account.contacts.resolved_contacts(use_crm_v2: Current.account.feature_enabled?('crm_v2'))

    @resolved_contacts = @resolved_contacts.tagged_with(params[:labels], any: true) if params[:labels].present?
    @resolved_contacts
  end

  def set_pagination_params
    @current_page = params[:page] || 1
    requested_per_page = params[:per_page].to_i
    @per_page = ALLOWED_PER_PAGE.include?(requested_per_page) ? requested_per_page : DEFAULT_PER_PAGE
  end

  def human_user
    user = Current.user
    return unless user.is_a?(User)
    return if user.id == Conversation.ai_user_id || AiAssignmentAttempt.ia_driven_user?(user)

    user
  end

  # An agent's switch is a manual opt-out; any other caller says where it came from.
  def opt_out_source
    return 'manual' if human_user

    MarketingOptOutable::SOURCES.include?(params[:source]) ? params[:source] : 'ai'
  end

  def fetch_contacts(contacts)
    # Build includes hash to avoid separate query when contact_inboxes are needed
    includes_hash = { avatar_attachment: [:blob] }
    includes_hash[:contact_inboxes] = { inbox: :channel } if @include_contact_inboxes

    filtrate(contacts)
      .includes(includes_hash)
      .page(@current_page)
      .per(@per_page)
  end

  def fetch_contacts_with_has_more(contacts)
    includes_hash = { avatar_attachment: [:blob] }
    includes_hash[:contact_inboxes] = { inbox: :channel } if @include_contact_inboxes

    # Calculate offset manually to fetch one extra record for has_more check
    offset = (@current_page.to_i - 1) * @per_page
    results = filtrate(contacts)
              .includes(includes_hash)
              .offset(offset)
              .limit(@per_page + 1)
              .to_a

    @has_more = results.size > @per_page
    results = results.first(@per_page) if @has_more
    @contacts_count = results.size
    results
  end

  def build_contact_inbox
    return if params[:inbox_id].blank?

    inbox = Current.account.inboxes.find(params[:inbox_id])
    ContactInboxBuilder.new(
      contact: @contact,
      inbox: inbox,
      source_id: params[:source_id]
    ).perform
  end

  # Adds the contacts holding a patient with the searched CPF.
  def with_patient_cpf(contacts)
    cpf = Contacts::PiiSearch.cpf(params[:q])
    return contacts unless cpf

    contacts.or(Current.account.contacts.where(id: Current.account.patients.where(cpf: cpf).select(:contact_id)))
  end

  def permitted_params
    params.permit(:name, :identifier, :email, :phone_number, :avatar, :blocked, :avatar_url, :language_id,
                  additional_attributes: {}, custom_attributes: {})
  end

  def contact_custom_attributes
    return @contact.custom_attributes.merge(permitted_params[:custom_attributes]) if permitted_params[:custom_attributes]

    @contact.custom_attributes
  end

  def contact_additional_attributes
    return @contact.additional_attributes.merge(permitted_params[:additional_attributes]) if permitted_params[:additional_attributes]

    @contact.additional_attributes
  end

  def contact_update_params
    permitted_params.except(:custom_attributes, :avatar_url)
                    .merge({ custom_attributes: contact_custom_attributes })
                    .merge({ additional_attributes: contact_additional_attributes })
  end

  def set_include_contact_inboxes
    @include_contact_inboxes = if params[:include_contact_inboxes].present?
                                 params[:include_contact_inboxes] == 'true'
                               else
                                 true
                               end
  end

  def ensure_contact_reachable
    return if capability_allowed?('module.contacts')

    conversations = Current.account.conversations.where(contact_id: @contact.id)
    raise Pundit::NotAuthorizedError unless Conversations::PermissionFilterService.new(conversations, Current.user, Current.account).perform.exists?
  end

  def fetch_contact
    contact_scope = Current.account.contacts
    contact_scope = contact_scope.includes(contact_inboxes: [:inbox]) if @include_contact_inboxes
    @contact = contact_scope.find(params[:id])
  end

  def process_avatar_from_url
    ::Avatar::AvatarFromUrlJob.perform_later(@contact, params[:avatar_url]) if params[:avatar_url].present?
  end

  # The restricted user only sees the masked name, photo, phone, e-mail and sensitive attributes, so
  # saving them back would write the masked value over the real one.
  def ensure_pii_untouched
    return unless contact_pii_restricted?
    return unless action_name == 'avatar' || params.keys.intersect?(PII_FIELDS) || custom_attribute_keys.intersect?(sensitive_attribute_keys)

    render json: { error: I18n.t('errors.contacts.pii_protected') }, status: :forbidden
  end

  def custom_attribute_keys
    attributes = params[:custom_attributes]
    attributes.respond_to?(:keys) ? attributes.keys : Array(attributes).map(&:to_s)
  end

  def sensitive_attribute_keys
    Current.account.custom_attribute_definitions.where(sensitive: true).pluck(:attribute_key)
  end

  def render_error(error, error_status)
    render json: error, status: error_status
  end
end

Api::V1::Accounts::ContactsController.prepend_mod_with('Api::V1::Accounts::ContactsController')
