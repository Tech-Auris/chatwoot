# The "Em atraso" tab and the "Inadimplência" column of Financeiro →
# Assinaturas: where each paired account is on the delinquency ladder, and
# which older monthly customers are late but not on it — the ones who would
# enter with the key on (Billing::LegacyMonthlyOverdueScan).
class Billing::DelinquencyOverview
  pattr_initialize [:scan!]

  def account_ids
    (entries.keys + Account.billing_overdue.where.not(stripe_customer_id: nil).ids).uniq
  end

  # `stage`: where the ladder has the account (Billing::DelinquencyLadder#stage);
  # `outside` for who is late and not on it, `manual` when the team suspended
  # the account before. Nil for an account with nothing late.
  def for(account)
    invoice = entries[account.id]&.invoice
    ladder = Billing::DelinquencyLadder.new(account)
    stage = ladder.stage || (invoice && (account.suspended? ? 'manual' : 'outside'))
    return if stage.nil?

    { stage: stage, ai_off_on: ladder.ai_off_on, suspension_on: ladder.suspension_on,
      invoice_url: account.billing_invoice_url, **invoice_details(invoice) }
  end

  private

  def entries
    @entries ||= scan.overdue.index_by { |entry| entry.account.id }
  end

  # A card invoice has no due date: it is late since it was issued.
  def invoice_details(invoice)
    return {} if invoice.nil?

    { invoice_url: invoice['hosted_invoice_url'], amount: invoice['amount_remaining'], currency: invoice['currency'],
      collection_method: invoice['collection_method'], overdue_since: invoice['due_date'] || invoice['created'] }
  end
end
