namespace :flows do
  desc 'Print every automation rule of an account as JSON (a copy to keep before turning the flow builder on)'
  task :backup_automations, [:account_id] => :environment do |_task, args|
    account = Account.find(args.fetch(:account_id))
    rules = account.automation_rules.order(:id).map { |rule| rule.attributes.except('account_id') }
    puts JSON.pretty_generate(account_id: account.id, exported_at: Time.current.iso8601, automation_rules: rules)
  end

  desc 'Bring back the Automations a flow builder account had (turn the flag off first)'
  task :restore_automations, [:account_id] => :environment do |_task, args|
    report = Flows::AutomationRestorer.new(Account.find(args.fetch(:account_id))).perform
    puts JSON.pretty_generate(report)
  end
end
