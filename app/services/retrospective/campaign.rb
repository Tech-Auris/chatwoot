# The 2026 "Retrospectiva" campaign of one account: the numbers are worked
# out once (Retrospective::YearSummaryService), stored on the account and only
# read afterwards. Every member of the account sees it from STARTS_ON to ENDS_ON; an account with
# the preview flag sees it earlier (account 1, so the team can check it).
class Retrospective::Campaign
  YEAR = 2026
  STORAGE_KEY = 'retrospective_2026'.freeze
  FEATURE = 'retrospective_2026'.freeze
  PREVIEW_FEATURE = 'retrospective_2026_preview'.freeze
  STARTS_ON = Date.new(2026, 12, 15)
  ENDS_ON = Date.new(2027, 1, 31)
  OFFICIAL_CUTOFF = Date.new(2026, 12, 14)
  PREVIEW_CUTOFF = Date.new(2026, 12, 9)
  # The whole-year message counts of the biggest accounts go past the app-wide
  # 14s statement timeout; this runs once per account, off-peak, one at a time.
  STATEMENT_TIMEOUT = '15min'.freeze

  def initialize(account)
    @account = account
  end

  def compute!(cutoff: OFFICIAL_CUTOFF)
    summary = Account.transaction do
      Account.connection.execute("SET LOCAL statement_timeout = '#{STATEMENT_TIMEOUT}'")
      Retrospective::YearSummaryService.new(
        account: @account, from: time_zone.local(YEAR, 1, 1), to: time_zone.local(cutoff.year, cutoff.month, cutoff.day).end_of_day
      ).perform
    end
    # Only this key changes; an old account failing a newer validation must still get its numbers.
    @account.update_column(:internal_attributes, # rubocop:disable Rails/SkipsModelValidations
                           @account.internal_attributes.merge(STORAGE_KEY => summary))
    summary
  end

  def visible?
    return false unless @account.feature_enabled?(FEATURE)
    return false if stored.blank? || stored['slides'].blank?

    today = Time.current.in_time_zone(time_zone).to_date
    return false if today > ENDS_ON

    today >= STARTS_ON || @account.feature_enabled?(PREVIEW_FEATURE)
  end

  def as_json(*)
    stored.merge(
      'year' => YEAR,
      'account_name' => @account.name,
      'starts_at' => time_zone.local(STARTS_ON.year, STARTS_ON.month, STARTS_ON.day).iso8601,
      'ends_at' => time_zone.local(ENDS_ON.year, ENDS_ON.month, ENDS_ON.day).end_of_day.iso8601
    )
  end

  private

  def stored
    @account.internal_attributes[STORAGE_KEY]
  end

  def time_zone
    ActiveSupport::TimeZone[@account.local_time_zone]
  end
end
