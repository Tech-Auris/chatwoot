namespace :subscriptions do
  # Accounts converted from a proposal before the subscription record existed
  # get it from their latest converted proposal, with the cycle counted from
  # the day the sale was converted. Safe to run again: an account that already
  # has one is left alone.
  desc 'Creates the subscription (Minha assinatura) of accounts converted from a proposal'
  task backfill: :environment do
    created = 0
    SalesQuote.converted.where.not(account_id: nil).includes(:items, :account).order(id: :desc).each do |quote|
      next if quote.account.nil? || quote.account.account_subscription.present?

      started_on = quote.events.where(event: 'converted').minimum(:created_at)&.to_date || quote.updated_at.to_date
      AccountSubscription.from_quote!(quote, started_on: started_on)
      created += 1
    end
    puts "Subscriptions created: #{created}"
  end
end

namespace :license_renewals do
  # Every semiannual or annual customer who pays by hand (PIX, AsaaS card in
  # instalments, boleto) gets the open license period of their next renewal,
  # dated from their subscription — the AsaaS sales converted before the period
  # existed, mostly. Safe to run again: an account with an open period is left
  # alone. Customers with no subscription (older ones, sold outside the hiring
  # area) only enter once their date and items are registered.
  desc 'Opens the license period of the manual-payment semiannual/annual subscriptions that have none'
  task backfill: :environment do
    opened = 0
    AccountSubscription.where(billing_cycle: %w[semiannual annual],
                              payment_method: %w[pix card boleto]).includes(:account).find_each do |subscription|
      next if LicenseRenewal.open_periods.exists?(account_id: subscription.account_id)

      due_on = subscription.renews_on(Date.current - 1.day)
      Billing::LicenseRenewalService.open_period(account: subscription.account, from: due_on - subscription.cycle_months.months,
                                                 quote: subscription.sales_quote)
      opened += 1
    end
    puts "License periods opened: #{opened}"
  end
end
