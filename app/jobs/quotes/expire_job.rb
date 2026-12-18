# Every day: the clinic proposals still out with the patient past their validity become expired.
class Quotes::ExpireJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    Quote.expirable.find_each do |quote|
      quote.transition!(:expired)
    end
  end
end
