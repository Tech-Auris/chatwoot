namespace :supabase do
  cliente_report = lambda do |results|
    results.each do |result|
      status = result.error || (result.differences.empty? ? 'ok' : "diferente: #{result.differences.join(', ')}")
      puts [result.account_id, result.account&.name, status].join(' | ')
    end
    puts "#{results.size} contas, #{results.count { |result| result.error || result.differences.any? }} com diferença ou erro"
  end

  desc 'Import the migrated columns of a Supabase cliente CSV export (owner contact, AI setup) into the accounts: rake "supabase:import_cliente[csv]"'
  task :import_cliente, [:csv] => :environment do |_task, args|
    cliente_report.call(Accounts::ClienteImport.new(csv_path: args.fetch(:csv), apply: true).perform)
  end

  desc 'Compare the migrated columns of a Supabase cliente CSV export with the accounts: rake "supabase:compare_cliente[csv]"'
  task :compare_cliente, [:csv] => :environment do |_task, args|
    cliente_report.call(Accounts::ClienteImport.new(csv_path: args.fetch(:csv)).perform)
  end

  desc 'Check the secretary inboxes of a Supabase cliente CSV export (id, chatwoot_inbox_id) against inboxes.secretary_enabled: ' \
       'rake "supabase:compare_cliente_inboxes[csv]"'
  task :compare_cliente_inboxes, [:csv] => :environment do |_task, args|
    results = Accounts::ClienteInboxesCheck.new(csv_path: args.fetch(:csv)).perform
    results.each { |result| puts [result.account_id, result.account&.name, result.status].join(' | ') }
    puts "#{results.size} contas, #{results.count(&:divergent?)} com diferença ou erro"
  end
end
