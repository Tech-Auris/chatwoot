namespace :retrospective do
  desc 'Turn on the Retrospectiva 2026 preview for one account, with the data cut on 09/12/2026'
  task :preview, [:account_id] => :environment do |_task, args|
    account = Account.find(args.fetch(:account_id))
    account.enable_features!(Retrospective::Campaign::PREVIEW_FEATURE)
    summary = Retrospective::Campaign.new(account).compute!(cutoff: Retrospective::Campaign::PREVIEW_CUTOFF)
    slides = summary['slides'].map { |slide| "#{slide['key']}=#{slide['value']}" }
    puts "#{account.id} | #{account.name} | #{slides.join(', ').presence || 'menos de 3 números bons: a retrospectiva não aparece'}"
  end
end
