# Rebuilds the account's clinic search index. `schedule` debounces: a burst of saves (a unit with its
# hours, a professional's schedule) enqueues one rebuild a few seconds later.
class Clinic::ReindexAccountJob < ApplicationJob
  queue_as :low

  DEBOUNCE = 5.seconds

  def self.schedule(account_id)
    return if account_id.blank?
    return unless Redis::Alfred.set(lock_key(account_id), 1, nx: true, ex: 1.minute.to_i)

    set(wait: DEBOUNCE).perform_later(account_id)
  end

  def self.lock_key(account_id)
    format('CLINIC_SEARCH_REINDEX:%<account_id>d', account_id: account_id)
  end

  def perform(account_id)
    Redis::Alfred.delete(self.class.lock_key(account_id))
    account = Account.find_by(id: account_id)
    Clinic::SearchIndexer.new(account).perform if account
  end
end
