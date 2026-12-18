# == Schema Information
#
# Table name: campaigns
#
#  id                                 :bigint           not null, primary key
#  audience                           :jsonb
#  audience_file_name                 :string
#  cadence_seconds                    :integer          default(10), not null
#  campaign_status                    :integer          default("active"), not null
#  campaign_type                      :integer          default("ongoing"), not null
#  conversation_label                 :string
#  description                        :text
#  enabled                            :boolean          default(TRUE)
#  message                            :text             not null
#  scheduled_at                       :datetime
#  skipped_blank_variable_count       :integer          default(0), not null
#  skipped_opt_out_count              :integer          default(0), not null
#  template_params                    :jsonb            not null
#  title                              :string           not null
#  trigger_only_during_business_hours :boolean          default(FALSE)
#  trigger_rules                      :jsonb
#  created_at                         :datetime         not null
#  updated_at                         :datetime         not null
#  account_id                         :bigint           not null
#  audience_source_id                 :bigint
#  display_id                         :integer          not null
#  inbox_id                           :bigint           not null
#  sender_id                          :integer
#
# Indexes
#
#  index_campaigns_on_account_id          (account_id)
#  index_campaigns_on_audience_source_id  (audience_source_id)
#  index_campaigns_on_campaign_status     (campaign_status)
#  index_campaigns_on_campaign_type       (campaign_type)
#  index_campaigns_on_inbox_id            (inbox_id)
#  index_campaigns_on_scheduled_at        (scheduled_at)
#
class Campaign < ApplicationRecord
  include Auditable
  auditable

  include UrlHelper
  include RecurrenceRuleValidatable

  MIN_CADENCE_SECONDS = 10

  validates :account_id, presence: true
  validates :inbox_id, presence: true
  validates :title, presence: true
  validates :message, presence: true
  # Floor of 10s so nothing — form, API or console — can queue a campaign that
  # bursts messages faster than the number's reputation tolerates.
  #
  # The value is validated for every campaign type, but only the one-off
  # WhatsApp flow spaces its sends by it today (see
  # Campaigns::PacedDispatchService). SMS campaigns still send inline, and
  # ongoing live chat campaigns fire one message per visitor, where delaying
  # would mean arriving after the visitor left the page.
  validates :cadence_seconds, numericality: { only_integer: true, greater_than_or_equal_to: MIN_CADENCE_SECONDS }
  validate :validate_campaign_inbox
  validate :validate_url
  validate :prevent_completed_campaign_from_update, on: :update
  validate :sender_must_belong_to_account
  validate :inbox_must_belong_to_account
  validate :saved_audience_within_limit, on: :create
  validate :template_quality_must_allow_sending, on: :create, unless: :skipped_reason?
  validate :template_variables_must_resolve, if: :template_variables_to_validate?
  validate :recurring_campaign_shape, if: :recurring?

  belongs_to :account
  belongs_to :inbox
  belongs_to :sender, class_name: 'User', optional: true
  # The saved audience (Marketing → Públicos) the campaign was sent to.
  belongs_to :audience_source, class_name: 'Audience', optional: true
  # A recurring campaign never sends by itself: each date becomes a one-off
  # "run" (a child campaign) that goes out like any other campaign.
  belongs_to :parent_campaign, class_name: 'Campaign', optional: true
  has_many :runs, class_name: 'Campaign', foreign_key: :parent_campaign_id, inverse_of: :parent_campaign, dependent: :destroy

  enum campaign_type: { ongoing: 0, one_off: 1 }
  # TODO : enabled attribute is unneccessary . lets move that to the campaign status with additional statuses like draft, disabled etc.
  enum campaign_status: { active: 0, completed: 1 }
  enum recurrence_status: { active: 0, paused: 1, ended: 2 }, _prefix: :recurrence

  scope :recurring, -> { where.not(recurrence_rule: nil) }
  scope :recurring_due, -> { recurring.recurrence_active.where(next_run_at: ..Time.current) }

  has_many :conversations, dependent: :nullify, autosave: true

  before_validation :ensure_correct_campaign_attributes
  before_save :schedule_recurrence, if: -> { recurring? && (recurrence_rule_changed? || scheduled_at_changed?) }
  after_commit :set_display_id, unless: :display_id?

  def recurring?
    recurrence_rule.present?
  end

  def trigger!
    return unless one_off?
    return if completed?
    return if recurring?

    execute_campaign
  end

  # Messages carry the campaign id inside `additional_attributes`, which no
  # index serves for an equality match. The window on `created_at` keeps the
  # lookup off a full scan of the account's messages — nothing from this
  # campaign can predate its own schedule. Without it, a large account hits
  # the statement timeout.
  def sent_messages
    account.messages
           .where('messages.created_at >= ?', (scheduled_at || created_at) - 1.hour)
           .where("messages.additional_attributes ->> 'campaign_id' = ?", id.to_s)
  end

  # Meta rates each template by how patients react to it. A Low (RED), paused
  # or disabled one is never sent to a whole audience.
  def template_blocked?
    return false unless inbox&.inbox_type == 'Whatsapp' && template_params.present?

    template_quality_blocks?(campaign_template)
  end

  # The first date from now on, keeping the time of day of the first send and
  # worked out in the clinic's time zone. Nil once the rule has ended.
  def upcoming_run_at(after: Time.current)
    date = scheduled_at
    while date && date <= after
      date = RecurringScheduledMessages::RecurrenceCalculatorService.new(
        recurrence_rule: recurrence_rule, last_date: date, time_zone: account.local_time_zone
      ).next_date
    end
    date unless past_recurrence_end?(date)
  end

  def past_recurrence_end?(date)
    rule = recurrence_rule.with_indifferent_access
    case rule[:end_type]
    when 'on_date'
      date.nil? || date > Date.iso8601(rule[:end_date]).in_time_zone(account.local_time_zone).end_of_day
    when 'after_count'
      runs.count >= rule[:end_count].to_i
    else
      date.nil?
    end
  end

  # A run of a recurring campaign leaves out whoever got any run of that same
  # campaign in the last `resend_after_days` (0 sends to everyone), so "toda
  # segunda para quem está sem atividade" doesn't repeat itself every week.
  def recently_reached_contact_ids(contact_ids)
    return [] if parent_campaign.nil? || parent_campaign.resend_after_days.to_i <= 0

    sibling_ids = parent_campaign.runs.where.not(id: id).pluck(:id).map(&:to_s)
    return [] if sibling_ids.empty?

    recent_messages = account.messages
                             .where(created_at: parent_campaign.resend_after_days.days.ago..)
                             .where("messages.additional_attributes ->> 'campaign_id' IN (?)", sibling_ids)
    Conversation.where(id: recent_messages.select(:conversation_id), contact_id: contact_ids).distinct.pluck(:contact_id)
  end

  private

  def schedule_recurrence
    self.recurrence_status ||= :active
    return if recurrence_ended?

    self.next_run_at = upcoming_run_at(after: 1.minute.ago)
    self.recurrence_status = :ended if next_run_at.nil?
  end

  # Only a saved audience is worked out again at each date, and recurring
  # sends go out only through the official API, like the campaign of today.
  def recurring_campaign_shape
    validate_recurrence_rule_fields(recurrence_rule)
    errors.add(:audience, 'must be a saved audience for a recurring campaign') if saved_audience_id.blank?
    errors.add(:inbox, 'must use the official WhatsApp API for a recurring campaign') unless inbox&.channel.try(:provider) == 'whatsapp_cloud'
  end

  def execute_campaign
    case inbox.inbox_type
    when 'Twilio SMS'
      Twilio::OneoffSmsCampaignService.new(campaign: self).perform
    when 'Sms'
      Sms::OneoffSmsCampaignService.new(campaign: self).perform
    when 'Whatsapp'
      Whatsapp::OneoffCampaignService.new(campaign: self).perform if account.feature_enabled?(:whatsapp_campaign)
    end
  end

  def set_display_id
    reload
  end

  def validate_campaign_inbox
    return unless inbox

    errors.add :inbox, 'Unsupported Inbox type' unless ['Website', 'Twilio SMS', 'Sms', 'Whatsapp'].include? inbox.inbox_type
  end

  # TO-DO we clean up with better validations when campaigns evolve into more inboxes
  def ensure_correct_campaign_attributes
    return if inbox.blank?

    if ['Twilio SMS', 'Sms', 'Whatsapp'].include?(inbox.inbox_type)
      self.campaign_type = 'one_off'
      self.scheduled_at ||= Time.now.utc
    else
      self.campaign_type = 'ongoing'
      self.scheduled_at = nil
    end
  end

  def validate_url
    return unless trigger_rules['url']

    use_http_protocol = trigger_rules['url'].starts_with?('http://') || trigger_rules['url'].starts_with?('https://')
    errors.add(:url, 'invalid') if inbox.inbox_type == 'Website' && !use_http_protocol
  end

  # Meta rates each template by how patients react to it. Sending a Low (RED),
  # paused or disabled one to a whole audience only hurts the number, so the
  # campaign is refused; Medium (YELLOW) goes out with a warning on screen.
  def template_quality_must_allow_sending
    return unless template_blocked?

    errors.add(:base, I18n.t('errors.campaigns.template_quality_blocked'))
  end

  # A blank variable, or a token that does not exist ({{contact_nome}}),
  # leaves the parameter empty for every contact and Meta refuses the whole
  # campaign (#132000), so it is caught when the campaign is saved.
  def template_variables_must_resolve
    Whatsapp::CampaignTemplateVariablesValidator.new(template: campaign_template, template_params: template_params)
                                                .errors.each { |message| errors.add(:base, message) }
  end

  def template_variables_to_validate?
    inbox&.inbox_type == 'Whatsapp' && template_params.present? && template_params_changed? && !skipped_reason?
  end

  def campaign_template
    Array(inbox.channel.message_templates).find do |template|
      template['name'] == template_params['name'] && template['language'] == template_params['language']
    end
  end

  def template_quality_blocks?(template)
    return false if template.blank?

    template.dig('quality_score', 'score') == 'RED' || template['status'].in?(%w[PAUSED DISABLED])
  end

  def inbox_must_belong_to_account
    return unless inbox

    return if inbox.account_id == account_id

    errors.add(:inbox_id, 'must belong to the same account as the campaign')
  end

  def sender_must_belong_to_account
    return unless sender

    return if account.users.exists?(id: sender.id)

    errors.add(:sender_id, 'must belong to the same account as the campaign')
  end

  # A recurring campaign never completes (it pauses or ends), and stays
  # editable while active: changes apply from the next date on.
  def prevent_completed_campaign_from_update
    return errors.add :status, 'The recurring campaign has ended' if recurring? && recurrence_ended? && !recurrence_status_changed?

    errors.add :status, 'The campaign is already completed' if !campaign_status_changed? && completed?
  end

  # creating db triggers
  trigger.before(:insert).for_each(:row) do
    "NEW.display_id := nextval('camp_dpid_seq_' || NEW.account_id);"
  end

  # A saved audience must exist in the account and fit the 10 thousand limit
  # (the campaign reads it again, and checks again, when it starts).
  def saved_audience_within_limit
    saved_id = saved_audience_id
    return if saved_id.blank?

    saved = account&.audiences&.find_by(id: saved_id)
    return errors.add(:audience, 'was not found') if saved.nil?

    errors.add(:audience, "has more than #{Audience::MAX_CONTACTS} contacts") if saved.contacts.count > Audience::MAX_CONTACTS
  end

  def saved_audience_id
    Array(audience).map(&:with_indifferent_access).find { |entry| entry[:type] == 'Audience' }&.dig(:id)
  end
end
