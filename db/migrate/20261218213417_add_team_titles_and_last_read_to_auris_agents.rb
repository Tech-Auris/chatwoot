# Auris Agents "Equipe" (T01b): the job title of each AI teammate and of each
# person in the clinic, and when the person last read each AI conversation.
class AddTeamTitlesAndLastReadToAurisAgents < ActiveRecord::Migration[7.1]
  AURIS_TITLES = { 'secretary' => 'Recepção', 'manager' => 'Gerente', 'marketing' => 'Marketing' }.freeze

  def up
    add_column :virtual_clinic_agents, :title, :string, limit: 40
    add_column :account_users, :title, :string, limit: 40
    add_column :virtual_clinic_threads, :last_read_at, :datetime

    AURIS_TITLES.each do |key, title|
      execute(sanitize(['UPDATE virtual_clinic_agents SET title = ? WHERE key = ? AND origin = 0 AND title IS NULL', title, key]))
    end
    # What was there before counts as read: nobody gets a pile of old answers as unread.
    execute('UPDATE virtual_clinic_threads SET last_read_at = updated_at WHERE last_read_at IS NULL')
  end

  def down
    remove_column :virtual_clinic_threads, :last_read_at
    remove_column :account_users, :title
    remove_column :virtual_clinic_agents, :title
  end

  private

  def sanitize(sql)
    ActiveRecord::Base.sanitize_sql_array(sql)
  end
end
