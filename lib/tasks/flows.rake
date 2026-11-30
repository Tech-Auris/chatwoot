namespace :flows do
  desc 'Bring an account\'s Automations into Fluxos (idempotent). Usage: rake flows:migrate_automations[ACCOUNT_ID]'
  task :migrate_automations, [:account_id] => :environment do |_task, args|
    account = Account.find(args[:account_id])
    report = Flows::AutomationMigrator.new(account).perform
    puts "Migrated #{report[:migrated].size} rule(s)"
    report[:migrated].each { |row| puts "  rule #{row[:rule_id]} → flow #{row[:flow_id]} (#{row[:name]})" }
    report[:skipped].each { |row| puts "  skipped rule #{row[:rule_id]} (#{row[:name]}): #{row[:reason]}" }
  end
end
