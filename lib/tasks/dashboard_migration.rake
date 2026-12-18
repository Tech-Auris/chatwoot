namespace :dashboard_migration do
  desc 'Import one clinic from the Dashboard: rake dashboard_migration:import ACCOUNT_ID=1 [APPLY=true] [FILE=export.json] (dry-run by default)'
  task import: :environment do
    account = Account.find(ENV.fetch('ACCOUNT_ID'))
    data = ENV['FILE'].present? ? DashboardMigration::Source.from_file(ENV['FILE']) : DashboardMigration::Source.from_db(account.id)
    apply = ENV['APPLY'] == 'true'
    puts DashboardMigration::ImportService.new(account: account, data: data, apply: apply).perform
    puts apply ? 'Aplicado.' : 'Dry-run: nada foi gravado. Use APPLY=true para gravar.'
  end
end
