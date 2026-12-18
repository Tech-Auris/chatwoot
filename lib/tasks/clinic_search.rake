namespace :clinic do
  desc 'Rebuild the clinic search index of an account and queue its embeddings: rake clinic:rebuild_search_index ACCOUNT_ID=1'
  task rebuild_search_index: :environment do
    account = Account.find(ENV.fetch('ACCOUNT_ID') { abort 'Usage: rake clinic:rebuild_search_index ACCOUNT_ID=<id>' })
    count = Clinic::SearchIndexer.new(account).perform
    puts "Clinic search index of account #{account.id}: #{count} entries"
  end
end
