class Api::V1::Accounts::CampaignsController < Api::V1::Accounts::BaseController # rubocop:disable Metrics/ClassLength
  PREVIEW_PER_PAGE = 25
  REPORT_PER_PAGE = 25
  RUNS_LIMIT = 100

  before_action :campaign, except: [:index, :create, :import_audience, :audience_preview]
  before_action :check_authorization
  before_action :ensure_recurring, only: [:pause, :resume, :finish, :runs]
  before_action :ensure_not_ended, only: [:pause, :resume]

  # The runs of a recurring campaign show up only inside it (see #runs).
  def index
    @campaigns = Current.account.campaigns.where(parent_campaign_id: nil)
  end

  def show; end

  def create
    @campaign = Current.account.campaigns.create!(campaign_params)
  end

  def update
    @campaign.update!(campaign_params)
  end

  def destroy
    @campaign.destroy!
    head :ok
  end

  # Pausing stops the next dates; resuming picks up from the next date from
  # now on. Ending is for good.
  def pause
    @campaign.recurrence_paused!
    render :show
  end

  def resume
    @campaign.update!(recurrence_status: :active, next_run_at: @campaign.upcoming_run_at)
    @campaign.recurrence_ended! if @campaign.next_run_at.nil?
    render :show
  end

  def finish
    @campaign.update!(recurrence_status: :ended, next_run_at: nil)
    render :show
  end

  # One row per date of a recurring campaign, newest first: who the audience
  # was at that moment, and what came of it.
  def runs
    runs = @campaign.runs.order(scheduled_at: :desc).limit(RUNS_LIMIT)
    render json: { payload: runs.map { |run| serialize_run(run) } }
  end

  # Turns an uploaded CSV into contacts before the campaign is created, so the
  # operator sees what the file produced — and can fix it — instead of finding
  # out only when the campaign fires.
  def import_audience
    result = Campaigns::AudienceCsvImportService.new(account: Current.account, file: params.require(:file)).perform

    render json: result
  rescue Campaigns::AudienceCsvImportService::InvalidFile => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # Delivery report of a campaign: the totals on top and one row per message,
  # so the team can tell what actually reached each contact.
  # The totals and the failure breakdown cover the whole campaign; the search
  # (contact name or phone) and the status filter only narrow the rows.
  def report
    messages = @campaign.sent_messages
    page = filtered_report_messages(messages).reorder(created_at: :desc).page(params[:page] || 1).per(REPORT_PER_PAGE)

    render json: {
      campaign: serialized_campaign,
      summary: report_summary(messages),
      failure_reasons: Messages::FailureReasons.call(messages),
      messages: page.map { |message| serialize_report_message(message) },
      meta: {
        current_page: page.current_page,
        total_pages: page.total_pages,
        total_count: page.total_count,
        per_page: REPORT_PER_PAGE
      }
    }
  end

  # Lists exactly who the campaign would reach, for either audience source, so
  # the operator can check the list before scheduling instead of after.
  def audience_preview
    contacts = preview_contacts.page(params[:page] || 1).per(PREVIEW_PER_PAGE)

    render json: {
      contacts: contacts.map { |contact| serialize_preview_contact(contact) },
      meta: {
        current_page: contacts.current_page,
        total_pages: contacts.total_pages,
        total_count: contacts.total_count,
        without_phone_count: preview_contacts.where(phone_number: [nil, '']).count,
        opted_out_count: preview_contacts.where(marketing_opt_out: true).where.not(phone_number: [nil, '']).count
      }
    }
  end

  private

  # Rendered through the same partial the list screen uses, so the report page
  # can show the campaign with the very same card instead of a second, drifting
  # copy of those fields.
  def serialized_campaign
    JSON.parse(
      render_to_string(partial: 'api/v1/models/campaign', formats: [:json], locals: { resource: @campaign })
    )
  end

  REPORT_STATUSES = %w[sent delivered read failed].freeze

  def serialize_run(run)
    messages = run.sent_messages
    {
      id: run.display_id,
      scheduled_at: run.scheduled_at.to_i,
      status: run.campaign_status,
      skipped_reason: run.skipped_reason,
      audience_count: run.completed? ? Array(run.audience).count { |entry| entry['type'] == 'Contact' } + run.skipped_recent_count : nil,
      sent_count: messages.count,
      skipped_recent_count: run.skipped_recent_count,
      skipped_opt_out_count: run.skipped_opt_out_count,
      replies_count: replies_count(run, messages)
    }
  end

  # Conversations that got this run's message and had an answer from the
  # contact after it.
  def replies_count(run, messages)
    Current.account.messages.incoming
           .where(conversation_id: messages.select(:conversation_id))
           .where(created_at: run.scheduled_at..)
           .distinct.count(:conversation_id)
  end

  def filtered_report_messages(messages)
    messages = messages.where(status: params[:status]) if REPORT_STATUSES.include?(params[:status])
    query = params[:q].to_s.strip
    return messages if query.blank?

    messages.joins(conversation: :contact).where(contact_search_sql(query))
  end

  # Name, or phone typed with or without formatting ("11 99296-3408" finds
  # "+5511992963408").
  def contact_search_sql(query)
    digits = query.gsub(/\D/, '')
    sql = 'contacts.name ILIKE :term OR contacts.phone_number ILIKE :term'
    sql += " OR regexp_replace(contacts.phone_number, '\\D', '', 'g') LIKE :digits" if digits.length >= 3
    [sql, { term: "%#{ActiveRecord::Base.sanitize_sql_like(query)}%", digits: "%#{digits}%" }]
  end

  def report_summary(messages)
    counts = messages.reorder(nil).group(:status).count
    total = counts.values.sum
    failed = counts['failed'].to_i
    delivered = counts['delivered'].to_i + counts['read'].to_i

    {
      total: total,
      accepted: total - failed,
      failed: failed,
      delivered: delivered,
      read: counts['read'].to_i,
      # Accepted by Meta over everything we tried to send. Delivery to the
      # handset is reported separately, since it depends on the recipient.
      success_rate: total.zero? ? 0 : ((total - failed).to_f / total * 100).round(1),
      # Never sent: the contact has the marketing opt-out on.
      skipped_opt_out: campaign.skipped_opt_out_count,
      # Never sent: a template variable rendered empty for the contact.
      skipped_blank_variable: campaign.skipped_blank_variable_count
    }
  end

  def serialize_report_message(message)
    contact = message.conversation&.contact

    {
      id: message.id,
      status: message.status,
      # Campaign messages are created together and dispatched apart, so the
      # send time is the stamped dispatch — creation only answers for messages
      # that predate the pacing.
      sent_at: message.additional_attributes&.dig('campaign_dispatch_at') || message.created_at.to_i,
      created_at: message.created_at.to_i,
      error: message.external_error,
      contact_name: contact&.name,
      contact_phone: contact&.phone_number,
      conversation_id: message.conversation&.display_id
    }
  end

  # Mirrors Whatsapp::OneoffCampaignService: an explicit contact list wins,
  # otherwise the labels select the audience.
  # Who the audience is, by source: a saved audience, a contact list (an
  # imported file) or labels.
  def preview_contacts
    @preview_contacts ||= if params[:audience_id].present?
                            Current.account.audiences.find(params[:audience_id]).contacts.reorder(:name)
                          elsif Array(params[:contact_ids]).compact_blank.any?
                            Current.account.contacts.where(id: Array(params[:contact_ids]).compact_blank).order(:name)
                          else
                            labeled_preview_contacts
                          end
  end

  def labeled_preview_contacts
    labels = Current.account.labels.where(id: Array(params[:label_ids]).compact_blank).pluck(:title)
    Current.account.contacts.tagged_with(labels, any: true).order(:name)
  end

  def serialize_preview_contact(contact)
    {
      id: contact.id,
      name: contact.name,
      email: contact.email,
      phone_number: contact.phone_number,
      # The campaign skips contacts without a number or with the marketing
      # opt-out on, so the preview says so up front rather than letting them
      # silently drop at send time.
      will_receive: contact.phone_number.present? && !contact.marketing_opt_out?,
      opted_out: contact.marketing_opt_out?
    }
  end

  def ensure_recurring
    render json: { error: 'Only a recurring campaign repeats' }, status: :unprocessable_entity unless @campaign.recurring?
  end

  # An ended recurring campaign never comes back.
  def ensure_not_ended
    render json: { error: 'The recurring campaign has ended' }, status: :unprocessable_entity if @campaign.recurrence_ended?
  end

  def campaign
    @campaign ||= Current.account.campaigns.find_by!(display_id: params[:id])
  end

  def campaign_params
    params.require(:campaign).permit(:title, :description, :message, :enabled, :trigger_only_during_business_hours, :inbox_id, :sender_id,
                                     :scheduled_at, :cadence_seconds, :conversation_label, :audience_file_name, :resend_after_days,
                                     audience: [:type, :id], trigger_rules: {}, template_params: {},
                                     recurrence_rule: [:frequency, :interval, :monthly_type, :monthly_week, :monthly_weekday, :month_day,
                                                       :year_day, :year_month, :end_type, :end_date, :end_count, { week_days: [] }])
  end
end
