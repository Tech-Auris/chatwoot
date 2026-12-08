# Grupo C of the Supabase `cliente` migration: checks `cliente.chatwoot_inbox_id`
# (the inboxes the secretary answers, as text like "48,79") against
# `inboxes.secretary_enabled`, from a CSV export with `id` and
# `chatwoot_inbox_id`. Read only: each divergence is fixed by hand, in
# AurisChat or in Supabase, and the check runs again until nothing differs.
class Accounts::ClienteInboxesCheck
  Result = Struct.new(:account_id, :account, :listed_disabled, :enabled_unlisted, :not_in_account, :error, keyword_init: true) do
    def divergences
      {
        'listadas no Supabase e desligadas no AurisChat' => listed_disabled,
        'ligadas no AurisChat e fora da lista' => enabled_unlisted,
        'inexistentes ou de outra conta' => not_in_account
      }.select { |_label, ids| ids&.any? }
    end

    def divergent?
      error.present? || divergences.any?
    end

    def status
      error || (divergent? ? divergences.map { |label, ids| "#{label}: #{ids.join(',')}" }.join('; ') : 'ok')
    end
  end

  def initialize(csv_path:)
    @csv_path = csv_path
  end

  def perform
    CSV.read(@csv_path, headers: true).map do |line|
      check(line['id'].to_i, line['chatwoot_inbox_id'].to_s.scan(/\d+/).map(&:to_i).uniq)
    end
  end

  private

  def check(account_id, listed)
    account = Account.find_by(id: account_id)
    return Result.new(account_id: account_id, error: 'conta não encontrada') if account.nil?

    inboxes = account.inboxes.pluck(:id, :secretary_enabled).to_h
    enabled = inboxes.select { |_id, secretary_enabled| secretary_enabled }.keys
    Result.new(account_id: account_id, account: account,
               listed_disabled: listed.select { |id| inboxes[id] == false },
               enabled_unlisted: enabled - listed,
               not_in_account: listed - inboxes.keys)
  end
end
