# The one place the delinquency ladder asks "does the customer have prepaid
# token credit?". With credit the AI stays on when a charge fails, because the
# usage is already paid for. There is no prepaid credit yet, so the answer is
# always no.
class Billing::PrepaidTokenBalance
  def self.available?(_account)
    false
  end
end
