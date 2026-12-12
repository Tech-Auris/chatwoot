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
