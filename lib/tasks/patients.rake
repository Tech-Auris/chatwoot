namespace :patients do
  # Bug 17th71ze61f: the AI used to save the WhatsApp profile name as the patient's name and then
  # skipped asking it. Clearing those names makes the AI ask; the screens show the contact's name.
  desc 'Clear the patient names copied from the contact: rake "patients:clear_profile_names[apply]" (counts only without apply)'
  task :clear_profile_names, [:apply] => :environment do |_task, args|
    patients = Patient.with_profile_name
    patients.group(:account_id).count.sort_by { |_account_id, count| -count }.each { |account_id, count| puts "conta #{account_id}: #{count}" }
    puts "total: #{patients.count}"
    next unless args[:apply] == 'apply'

    updated = patients.update_all(full_name: nil, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
    puts "#{updated} nomes apagados"
  end
end
