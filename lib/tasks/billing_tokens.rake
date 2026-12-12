namespace :billing do
  # Who has the AI on, is billed for tokens and has no way to pay them (no
  # saved card, no boleto allowed): the accounts Billing::TokenPaymentRequirement
  # warns once TOKEN_PAYMENT_METHOD_REQUIRED is on.
  desc 'List accounts with the AI on and no payment method for the tokens'
  task token_payment_missing: :environment do
    accounts = Billing::TokenPaymentRequirement.missing.order(:name)
    puts %w[account_id name status stripe_customer_id].join(';')
    accounts.each { |account| puts [account.id, account.name, account.status, account.stripe_customer_id].join(';') }
    puts "#{accounts.size} conta(s)"
  end

  # The accounts sold before the token payment method moved to the account:
  # the card of the proposal's Tokens step (made the default card in Stripe) or
  # the card waived by the seller (boleto). DRY_RUN=1 only lists them.
  desc 'Copy the token card (or boleto) of the proposals to their accounts'
  task backfill_token_payment_methods: :environment do
    dry_run = ENV['DRY_RUN'].present?
    quotes = SalesQuote.where.not(account_id: nil)
                       .where('token_payment_method_id IS NOT NULL OR token_card_waived_at IS NOT NULL')
                       .order(:created_at)
    quotes.includes(:account).find_each do |quote|
      account = quote.account
      next unless account.token_payment_method_none?

      method = quote.token_payment_method_id.present? ? 'card' : 'boleto'
      Billing::TokenPaymentMethod.new(account).adopt_from_quote!(quote) unless dry_run
      puts "#{account.id};#{account.name};#{method}#{' (dry run)' if dry_run}"
    rescue StandardError => e
      puts "#{account.id};#{account.name};erro: #{e.message}"
    end
  end
end
