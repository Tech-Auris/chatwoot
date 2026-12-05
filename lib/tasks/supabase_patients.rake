namespace :supabase do
  namespace :patients do
    patients_report = lambda do |problems|
      problems.each { |problem| puts problem }
      puts "#{problems.size} pendências ou diferenças"
    end

    desc 'Import the Supabase patient CSV export into the contacts: rake "supabase:patients:import[patient_csv,account_id]" (account_id optional)'
    task :import, [:patient_csv, :account_id] => :environment do |_task, args|
      patients_report.call(Contacts::PatientSupabaseImport.new(patient_csv: args.fetch(:patient_csv), account_id: args[:account_id],
                                                               apply: true).perform)
    end

    desc 'Compare the Supabase patient CSV export with the contacts: rake "supabase:patients:compare[patient_csv,account_id]" (account_id optional)'
    task :compare, [:patient_csv, :account_id] => :environment do |_task, args|
      patients_report.call(Contacts::PatientSupabaseImport.new(patient_csv: args.fetch(:patient_csv), account_id: args[:account_id]).perform)
    end
  end
end
